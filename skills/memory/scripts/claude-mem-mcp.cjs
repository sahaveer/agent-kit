// Launches claude-mem's MCP server from the newest installed plugin version,
// so Codex/agy configs keep working after claude-mem updates.
// Override the plugin cache folder with CLAUDE_MEM_PLUGIN_DIR if yours lives elsewhere.
const fs = require('fs'), path = require('path'), os = require('os');
const base = process.env.CLAUDE_MEM_PLUGIN_DIR ||
  path.join(os.homedir(), '.claude', 'plugins', 'cache', 'thedotmack', 'claude-mem');
const ver = s => s.split('-')[0].split('.').map(n => parseInt(n, 10) || 0);
const newer = (a, b) => { const x = ver(a), y = ver(b); for (let i = 0; i < 3; i++) if (x[i] !== y[i]) return y[i] - x[i]; return 0; };
let dirs = [];
try {
  dirs = fs.readdirSync(base).filter(n => /^\d/.test(n))
    .filter(n => !fs.existsSync(path.join(base, n, '.orphaned_at')))
    .filter(n => fs.existsSync(path.join(base, n, 'scripts', 'mcp-server.cjs')))
    .sort(newer);
} catch (e) { /* handled below */ }
if (process.argv.includes('--check')) {
  if (dirs.length) { process.stdout.write(path.join(base, dirs[0]) + '\n'); process.exit(0); }
  process.stderr.write('claude-mem plugin not found under ' + base + '\n'); process.exit(1);
}
if (!dirs.length) { process.stderr.write('claude-mem: mcp-server.cjs not found under ' + base + '\n'); process.exit(1); }
require(path.join(base, dirs[0], 'scripts', 'mcp-server.cjs'));
