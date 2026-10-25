#!/usr/bin/env node
// Builds ../Verses.lua, the addon's verse-of-the-day data. Not packaged with the addon.
//
//   node tools/build-verses.js --sample
//       Repeats tools/sample-references.txt to fill all 366 days.
//   YVP_APP_KEY=... node tools/build-verses.js --youversion
//       Uses YouVersion's verse-of-the-day calendar (GET /v1/verse-of-the-days).
//       Only the references come from YouVersion; bundling them needs YouVersion's OK.
//
// Verse text is always the public-domain King James Version, from bible-api.com.
// Responses are cached in tools/.cache so reruns don't refetch.
// Needs Node 18 or later (built-in fetch).

const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..');
const CACHE_DIR = path.join(__dirname, '.cache');
const OUTPUT = path.join(ROOT, 'Verses.lua');
const DELAY_MS = 2100; // bible-api.com allows 15 requests per 30 seconds.

// USFM book codes, as YouVersion's passage ids use them (e.g. "JHN.3.16").
const BOOKS = {
  GEN: 'Genesis', EXO: 'Exodus', LEV: 'Leviticus', NUM: 'Numbers', DEU: 'Deuteronomy',
  JOS: 'Joshua', JDG: 'Judges', RUT: 'Ruth', '1SA': '1 Samuel', '2SA': '2 Samuel',
  '1KI': '1 Kings', '2KI': '2 Kings', '1CH': '1 Chronicles', '2CH': '2 Chronicles',
  EZR: 'Ezra', NEH: 'Nehemiah', EST: 'Esther', JOB: 'Job', PSA: 'Psalms', PRO: 'Proverbs',
  ECC: 'Ecclesiastes', SNG: 'Song of Solomon', ISA: 'Isaiah', JER: 'Jeremiah',
  LAM: 'Lamentations', EZK: 'Ezekiel', DAN: 'Daniel', HOS: 'Hosea', JOL: 'Joel', AMO: 'Amos',
  OBA: 'Obadiah', JON: 'Jonah', MIC: 'Micah', NAM: 'Nahum', HAB: 'Habakkuk',
  ZEP: 'Zephaniah', HAG: 'Haggai', ZEC: 'Zechariah', MAL: 'Malachi', MAT: 'Matthew',
  MRK: 'Mark', LUK: 'Luke', JHN: 'John', ACT: 'Acts', ROM: 'Romans', '1CO': '1 Corinthians',
  '2CO': '2 Corinthians', GAL: 'Galatians', EPH: 'Ephesians', PHP: 'Philippians',
  COL: 'Colossians', '1TH': '1 Thessalonians', '2TH': '2 Thessalonians', '1TI': '1 Timothy',
  '2TI': '2 Timothy', TIT: 'Titus', PHM: 'Philemon', HEB: 'Hebrews', JAS: 'James',
  '1PE': '1 Peter', '2PE': '2 Peter', '1JN': '1 John', '2JN': '2 John', '3JN': '3 John',
  JUD: 'Jude', REV: 'Revelation',
};

// "JHN.3.16" -> "John 3:16"; "PHP.4.6-PHP.4.7" or "PHP.4.6-7" -> "Philippians 4:6-7".
function usfmToReference(id) {
  const [start, end] = id.split('-');
  const [book, chapter, verse] = start.split('.');
  if (!BOOKS[book] || !chapter) throw new Error(`Unknown passage id: ${id}`);
  let reference = `${BOOKS[book]} ${chapter}`;
  if (verse) reference += `:${verse}`;
  if (end) {
    const parts = end.split('.');
    const endVerse = parts[parts.length - 1];
    const endChapter = parts.length === 3 ? parts[1] : chapter;
    reference += endChapter === chapter ? `-${endVerse}` : `-${endChapter}:${endVerse}`;
  }
  return reference;
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function cachedJson(key, url, headers) {
  const file = path.join(CACHE_DIR, key.replace(/[^A-Za-z0-9.-]/g, '_') + '.json');
  if (fs.existsSync(file)) return JSON.parse(fs.readFileSync(file, 'utf8'));
  for (let attempt = 1; ; attempt++) {
    await sleep(DELAY_MS);
    const response = await fetch(url, { headers });
    if (response.status === 429 && attempt < 5) {
      await sleep(30000);
      continue;
    }
    if (!response.ok) throw new Error(`${url} -> HTTP ${response.status}`);
    const json = await response.json();
    fs.mkdirSync(CACHE_DIR, { recursive: true });
    fs.writeFileSync(file, JSON.stringify(json));
    return json;
  }
}

async function kjvText(reference) {
  const url = `https://bible-api.com/${encodeURIComponent(reference)}?translation=kjv`;
  const json = await cachedJson(`kjv-${reference}`, url);
  if (!json.text) throw new Error(`No text for ${reference}`);
  return json.text.replace(/\s+/g, ' ').trim();
}

// One reference per day; index 0 is day 1.
async function dayReferences(mode) {
  if (mode === '--sample') {
    const list = fs.readFileSync(path.join(__dirname, 'sample-references.txt'), 'utf8')
      .split(/\r?\n/).map((line) => line.trim()).filter((line) => line && !line.startsWith('#'));
    return Array.from({ length: 366 }, (_, index) => list[index % list.length]);
  }
  if (mode === '--youversion') {
    const key = process.env.YVP_APP_KEY;
    if (!key) throw new Error('Set YVP_APP_KEY to a YouVersion Platform app key.');
    const json = await cachedJson('youversion-calendar',
      'https://api.youversion.com/v1/verse-of-the-days', { 'X-YVP-App-Key': key });
    const byDay = new Map(json.data.map((entry) => [entry.day, usfmToReference(entry.passage_id)]));
    return Array.from({ length: 366 }, (_, index) => byDay.get(index + 1));
  }
  throw new Error('Usage: node tools/build-verses.js --sample | --youversion');
}

// A Lua string literal. "|" starts a WoW escape sequence, so it is doubled.
const luaString = (text) => '"' + text.replace(/\\/g, '\\\\').replace(/"/g, '\\"')
  .replace(/\|/g, '||').replace(/\n/g, '\\n') + '"';

async function main() {
  const mode = process.argv[2];
  const references = await dayReferences(mode);
  const texts = new Map();
  for (const reference of new Set(references.filter(Boolean))) {
    texts.set(reference, await kjvText(reference));
    process.stdout.write('.');
  }
  const youversion = mode === '--youversion';
  // YouVersion asked to be credited with a link to bible.com (email to Ric, 2026-10-25).
  const source = youversion
    ? 'Verse of the Day: YouVersion  |  Text: King James Version  |'
    : 'Sample verses, King James Version';
  const lines = [
    '-- Verses.lua',
    `-- Generated by tools/build-verses.js ${mode}. Do not edit by hand.`,
    '-- DD.VERSES[day of the year] = { reference, King James Version text }',
    '',
    'local _, DD = ...',
    '',
    `DD.VERSES_SOURCE = ${luaString(source)}`,
    ...(youversion ? [
      `DD.VERSES_LINK = ${luaString('https://www.bible.com')}`,
      `DD.VERSES_LINK_LABEL = ${luaString('www.bible.com')}`,
    ] : []),
    '',
    'DD.VERSES = {',
  ];
  references.forEach((reference, index) => {
    if (reference) {
      lines.push(`    [${index + 1}] = { ${luaString(reference)}, ${luaString(texts.get(reference))} },`);
    }
  });
  lines.push('}', '');
  fs.writeFileSync(OUTPUT, lines.join('\n'));
  console.log(`\nWrote ${OUTPUT}: ${references.filter(Boolean).length} days, ${texts.size} passages.`);
}

main().catch((error) => {
  console.error(error.message);
  process.exit(1);
});
