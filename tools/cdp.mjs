// usage: node cdp.mjs eval "<js>" | shot out.png | click x y | hover x y
const [cmd, arg] = process.argv.slice(2);
const list = await (await fetch('http://localhost:9222/json/list')).json();
const page = process.env.TARGET ? list.find(p => p.title.includes(process.env.TARGET)) : list.find(p => p.url.includes('xpui'));
const ws = new WebSocket(page.webSocketDebuggerUrl);
let id = 0; const pending = {};
const send = (method, params={}) => new Promise(r => { pending[++id] = r; ws.send(JSON.stringify({id, method, params})); });
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id && pending[m.id]) pending[m.id](m); };
await new Promise(r => ws.onopen = r);
if (cmd === 'eval') {
  const r = await send('Runtime.evaluate', {expression: arg, awaitPromise: true, returnByValue: true});
  console.log(JSON.stringify(r.result.result?.value ?? r.result, null, 1));
} else if (cmd === 'shot') {
  const r = await send('Page.captureScreenshot', {format: 'png'});
  (await import('fs')).writeFileSync(arg, Buffer.from(r.result.data, 'base64'));
  console.log('saved', arg);
} else if (cmd === 'emulate') {
  // keep the emulation alive briefly then shoot: emulate light|dark out.png
  await send('Emulation.setEmulatedMedia', {features: [{name: 'prefers-color-scheme', value: arg}]});
  await new Promise(r => setTimeout(r, 1500));
  const r = await send('Page.captureScreenshot', {format: 'png'});
  (await import('fs')).writeFileSync(process.argv[4], Buffer.from(r.result.data, 'base64'));
  console.log('saved', process.argv[4]);
}
else if (cmd === 'hover') {
  await send('Input.dispatchMouseEvent', {type: 'mouseMoved', x: Number(arg), y: Number(process.argv[4])});
  console.log('hovered', arg, process.argv[4]);
}
else if (cmd === 'click') {
  // A real mouse click through Chromium's input pipeline (hit testing, pointer-events), in CSS pixels.
  const [x, y] = [Number(arg), Number(process.argv[4])];
  for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased']) {
    await send('Input.dispatchMouseEvent', {type, x, y, button: type === 'mouseMoved' ? 'none' : 'left', clickCount: type === 'mouseMoved' ? 0 : 1});
  }
  console.log('clicked', x, y);
}
ws.close(); process.exit(0);
