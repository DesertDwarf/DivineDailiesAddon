#!/usr/bin/env node
// Builds ../Verses.lua, the addon's verse-of-the-day data. Not packaged with the addon.
//
//   node tools/build-verses.js --sample
//       Repeats tools/sample-references.txt to fill all 366 days, in the King James Version.
//   YVP_APP_KEY=... node tools/build-verses.js --youversion [--bible=<id>]
//       Uses YouVersion's verse-of-the-day calendar (GET /v1/verse-of-the-days).
//       YouVersion allowed bundling the references (email to Ric, 2026-10-25).
//       With --bible=<id>, the text comes from that YouVersion Bible (GET /v1/bibles/<id> and
//       /v1/bibles/<id>/passages/<passage>). The app needs access to that Bible in the portal,
//       and permission to bundle its text. Without --bible, the text is the King James Version.
//
// King James Version text comes from bible-api.com (public domain).
// Responses are cached in tools/.cache so reruns don't refetch.
// Needs Node 18 or later (built-in fetch).

const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..');
const CACHE_DIR = path.join(__dirname, '.cache');
const OUTPUT = process.env.VERSES_OUT || path.join(ROOT, 'Verses.lua'); // VERSES_OUT: trial builds
const BIBLE_API_DELAY_MS = 2100; // bible-api.com allows 15 requests per 30 seconds.
const YOUVERSION_DELAY_MS = 1100; // YouVersion returned HTTP 429 after ~210 requests at 4 per second.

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

async function cachedJson(key, url, headers, delayMs) {
  const file = path.join(CACHE_DIR, key.replace(/[^A-Za-z0-9.-]/g, '_') + '.json');
  if (fs.existsSync(file)) return JSON.parse(fs.readFileSync(file, 'utf8'));
  for (let attempt = 1; ; attempt++) {
    await sleep(delayMs);
    const response = await fetch(url, { headers });
    if (response.status === 429 && attempt < 10) {
      await sleep(60000);
      continue;
    }
    if (response.status === 403) throw new Error(`${url} -> HTTP 403: this app key has no access to it.`);
    if (!response.ok) throw new Error(`${url} -> HTTP ${response.status}`);
    const json = await response.json();
    fs.mkdirSync(CACHE_DIR, { recursive: true });
    fs.writeFileSync(file, JSON.stringify(json));
    return json;
  }
}

const collapse = (text) => text.replace(/\s+/g, ' ').trim();

async function kjvText(reference) {
  const url = `https://bible-api.com/${encodeURIComponent(reference)}?translation=kjv`;
  const json = await cachedJson(`kjv-${reference}`, url, undefined, BIBLE_API_DELAY_MS);
  if (!json.text) throw new Error(`No text for ${reference}`);
  return collapse(json.text);
}

function youVersionHeaders() {
  const key = process.env.YVP_APP_KEY;
  if (!key) throw new Error('Set YVP_APP_KEY to a YouVersion Platform app key.');
  return { 'X-YVP-App-Key': key };
}

const youVersionJson = (key, apiPath) =>
  cachedJson(key, `https://api.youversion.com${apiPath}`, youVersionHeaders(), YOUVERSION_DELAY_MS);

// { reference, text } in that Bible's own wording, so the reference matches the translation.
async function youVersionVerse(bibleId, passageId) {
  const json = await youVersionJson(`yv-${bibleId}-${passageId}`,
    `/v1/bibles/${bibleId}/passages/${passageId}?format=text`);
  if (!json.content) throw new Error(`No text for ${passageId} in Bible ${bibleId}`);
  return { reference: json.reference, text: collapse(json.content) };
}

// One entry per day, index 0 is day 1: { reference, passageId } (passageId only from YouVersion).
async function dayEntries(mode) {
  if (mode === '--sample') {
    const list = fs.readFileSync(path.join(__dirname, 'sample-references.txt'), 'utf8')
      .split(/\r?\n/).map((line) => line.trim()).filter((line) => line && !line.startsWith('#'));
    return Array.from({ length: 366 }, (_, index) => ({ reference: list[index % list.length] }));
  }
  if (mode === '--youversion') {
    const json = await youVersionJson('youversion-calendar', '/v1/verse-of-the-days');
    const byDay = new Map(json.data.map((entry) =>
      [entry.day, { reference: usfmToReference(entry.passage_id), passageId: entry.passage_id }]));
    return Array.from({ length: 366 }, (_, index) => byDay.get(index + 1));
  }
  throw new Error('Usage: node tools/build-verses.js --sample | --youversion [--bible=<id>]');
}

// A Lua string literal. "|" starts a WoW escape sequence, so it is doubled.
const luaString = (text) => '"' + text.replace(/\\/g, '\\\\').replace(/"/g, '\\"')
  .replace(/\|/g, '||').replace(/\n/g, '\\n') + '"';

async function main() {
  const mode = process.argv[2];
  const bibleArg = process.argv.slice(3).find((arg) => arg.startsWith('--bible='));
  const bibleId = bibleArg && bibleArg.slice('--bible='.length);
  if (bibleId && mode !== '--youversion') throw new Error('--bible needs --youversion.');

  let translation = 'King James Version';
  let copyright = '';
  if (bibleId) {
    const bible = await youVersionJson(`yv-bible-${bibleId}`, `/v1/bibles/${bibleId}`);
    translation = bible.localized_abbreviation || bible.abbreviation;
    copyright = collapse(bible.copyright || '');
  }

  const entries = await dayEntries(mode);
  const verses = new Map(); // passageId (or reference, for samples) -> { reference, text }
  for (const entry of entries.filter(Boolean)) {
    const key = entry.passageId || entry.reference;
    if (verses.has(key)) continue;
    verses.set(key, bibleId
      ? await youVersionVerse(bibleId, entry.passageId)
      : { reference: entry.reference, text: await kjvText(entry.reference) });
    process.stdout.write('.');
  }

  const youversion = mode === '--youversion';
  // YouVersion asked to be credited with a link to bible.com (email to Ric, 2026-10-25).
  const source = youversion
    ? `Verse of the Day: YouVersion  |  Text: ${translation}  |`
    : 'Sample verses, King James Version';
  const lines = [
    '-- Verses.lua',
    `-- Generated by tools/build-verses.js ${process.argv.slice(2).join(' ')}. Do not edit by hand.`,
    `-- DD.VERSES[day of the year] = { reference, text (${translation}) }`,
    '',
    'local _, DD = ...',
    '',
    `DD.VERSES_SOURCE = ${luaString(source)}`,
    ...(copyright ? [`DD.VERSES_COPYRIGHT = ${luaString(copyright)}`] : []),
    ...(youversion ? [
      `DD.VERSES_LINK = ${luaString('https://www.bible.com')}`,
      `DD.VERSES_LINK_LABEL = ${luaString('www.bible.com')}`,
    ] : []),
    '',
    'DD.VERSES = {',
  ];
  entries.forEach((entry, index) => {
    if (!entry) return;
    const verse = verses.get(entry.passageId || entry.reference);
    lines.push(`    [${index + 1}] = { ${luaString(verse.reference)}, ${luaString(verse.text)} },`);
  });
  lines.push('}', '');
  fs.writeFileSync(OUTPUT, lines.join('\n'));
  console.log(`\nWrote ${OUTPUT}: ${entries.filter(Boolean).length} days, ${verses.size} passages, ${translation}.`);
}

main().catch((error) => {
  console.error(error.message);
  process.exit(1);
});
