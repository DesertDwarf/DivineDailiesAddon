// Runs the addon's tests outside the game: `npm test` from the tools folder.
// Every *.test.lua file runs in a fresh Lua 5.4 engine (wasmoon) with the addon's Lua
// sources available as SRC.<FileName> (SRC.Core, SRC.UI, ...). Before that, each addon
// file is parsed as Lua 5.1, the version WoW uses, to catch syntax errors.

const fs = require('fs');
const path = require('path');
const luaparse = require('luaparse');
const { LuaFactory } = require('wasmoon');

const ADDON = path.join(__dirname, '..', '..');
const sources = {};
for (const file of fs.readdirSync(ADDON).filter((name) => name.endsWith('.lua'))) {
  // WoW accepts either line ending; tests match on "\n", so normalize.
  sources[path.basename(file, '.lua')] = fs.readFileSync(path.join(ADDON, file), 'utf8').replace(/\r\n/g, '\n');
}

(async () => {
  let failed = false;
  for (const [name, source] of Object.entries(sources)) {
    try {
      luaparse.parse(source, { luaVersion: '5.1' });
    } catch (error) {
      console.log(`SYNTAX ${name}.lua: ${error.message}`);
      failed = true;
    }
  }

  const factory = new LuaFactory();
  for (const file of fs.readdirSync(__dirname).filter((name) => name.endsWith('.test.lua')).sort()) {
    const lua = await factory.createEngine();
    lua.global.set('SRC', sources);
    lua.global.set('print', (...args) => console.log(`  ${args.join('\t')}`));
    console.log(file);
    try {
      await lua.doString(fs.readFileSync(path.join(__dirname, file), 'utf8'));
    } catch (error) {
      console.log(`  ERROR: ${error.message.split('\n')[0]}`);
      failed = true;
    } finally {
      lua.global.close();
    }
  }
  process.exitCode = failed ? 1 : 0;
})();
