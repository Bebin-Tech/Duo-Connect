// Runs the official Firebase MCP server with its own bundled MCP SDK.
// No service-account files or copied access tokens are needed.
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import fs from 'node:fs/promises';

const [cacheRoot, operation = 'list', argumentFile] = process.argv.slice(2);
if (!cacheRoot) throw new Error('Pass the npm execution cache root containing firebase-tools.');
const moduleRoot = path.join(cacheRoot, 'node_modules');
const { Client } = await import(pathToFileURL(path.join(moduleRoot, '@modelcontextprotocol/sdk/dist/esm/client/index.js')));
const { StdioClientTransport } = await import(pathToFileURL(path.join(moduleRoot, '@modelcontextprotocol/sdk/dist/esm/client/stdio.js')));
const client = new Client({ name: 'duoconnect-setup', version: '1.0.0' });
const transport = new StdioClientTransport({
  command: process.execPath,
  args: [path.join(moduleRoot, 'firebase-tools/lib/bin/firebase.js'), 'mcp', '--dir', process.cwd()],
  env: { ...process.env, IS_FIREBASE_MCP: 'true' },
  stderr: 'inherit',
});
try {
  await client.connect(transport);
  if (operation === 'list') {
    const result = await client.listTools();
    await fs.mkdir('.dart_tool/firebase_setup', {recursive: true});
    await fs.writeFile('.dart_tool/firebase_setup/tool-schema.json', JSON.stringify(result.tools, null, 2));
    console.log(JSON.stringify(result.tools.map(t => t.name), null, 2));
  } else {
    const args = argumentFile ? JSON.parse(await fs.readFile(argumentFile, 'utf8')) : {};
    console.log(JSON.stringify(await client.callTool({ name: operation, arguments: args }), null, 2));
  }
} finally {
  await client.close();
}
