const fs = require('fs');
const path = require('path');
const vm = require('vm');

const root = path.resolve(__dirname, '..');
const source = fs.readFileSync(path.join(root, 'NonoWidget.ps1'), 'utf8');
const fnStart = source.indexOf('function Get-TickerHtml(');
const fnEnd = source.indexOf('function Initialize-TickerWebBrowser', fnStart);
if (fnStart < 0 || fnEnd < 0) throw new Error('Get-TickerHtml production function not found');
const fn = source.slice(fnStart, fnEnd);
const scriptMatch = fn.match(/<script>\s*([\s\S]*?)\s*<\/script>/);
if (!scriptMatch) throw new Error('Production ticker script not found');

function productionScript(speed) {
  const items = [
    { h: '🎮 파트1 내용', p: 'A.json' }, { h: '🛒 파트2 내용', p: 'A.json' },
    { h: '🔥 파트3 내용', p: 'A.json' }, { h: '📈 파트4 내용', p: 'A.json' },
  ];
  let js = scriptMatch[1];
  const replacements = new Map([
    ['$itemsJson', JSON.stringify(items)], ['$startIndex', '0'], ['$order', 'sequential'],
    ['$repeat', '1'], ['$($spd.PxPerSec)', String(speed)], ['$($spd.SlideMs)', '1400'],
    ['$($spd.FadeMs)', '1400'], ['$holdMs', '4000'], ['$mode', 'scroll'], ['$windowChromeJs', 'false'], ['$pauseOnHover', 'true'],
  ]);
  for (const [from, to] of [...replacements].sort((a, b) => b[0].length - a[0].length)) js = js.split(from).join(to);
  if (/\$\([^)]+\)|\$[A-Za-z_{]/.test(js)) throw new Error('Unexpanded PowerShell token in engine fixture');
  return js;
}

class Node {
  constructor(width = 220) { this.style = {}; this.offsetWidth = width; this.scrollWidth = width; this.visualWidth = Math.max(1, width - 20); this.innerHTML = ''; this.attrs = {}; }
  setAttribute(k, v) { this.attrs[k] = v; }
  x() { const m = String(this.style.transform || '').match(/translate3d\(([-0-9.]+)px/); return m ? Number(m[1]) : 0; }
  querySelector(sel) {
    if (sel !== 'a') return null;
    const parent = this;
    return { offsetWidth: parent.visualWidth, scrollWidth: parent.visualWidth, getBoundingClientRect() { const left = parent.x() + 10; return { left, right: left + parent.visualWidth, width: parent.visualWidth }; } };
  }
}


function makeEngine(speed) {
  const nodes = { stage: new Node(620), a: new Node(), b: new Node(), empty: new Node() };
  let queue = [];
  const document = { title: '', getElementById: id => nodes[id] };
  const window = {};
  const context = { document, window, Date, Math, Array, Number, setTimeout: fn => fn(), requestAnimationFrame: fn => queue.push(fn) };
  vm.runInNewContext(productionScript(speed), context, { filename: 'Get-TickerHtml.engine.js' });
  function frame(ts) { const jobs = queue; queue = []; for (const job of jobs) job(ts); }
  function x() {
    const m = String(nodes.a.style.transform || '').match(/translate3d\(([-0-9.]+)px/);
    return m ? Number(m[1]) : 0;
  }
  return { frame, x, nodes, window };
}

for (const speed of [12, 20, 28]) {
  const main = makeEngine(speed), mini = makeEngine(speed);
  main.frame(0); mini.frame(0);
  const m0 = main.x(), f0 = mini.x();
  for (let i = 1; i <= 300; i++) { const ts = i * (1000 / 60); main.frame(ts); mini.frame(ts); }
  const md = Math.abs(main.x() - m0), fd = Math.abs(mini.x() - f0);
  const parity = Math.abs(md - fd) / Math.max(md, fd, 1);
  const expected = speed * 5;
  const rateError = Math.abs(md - expected) / expected;
  if (parity > 0.05) throw new Error(`${speed}px/s parity failed: main=${md}, mini=${fd}`);
  if (rateError > 0.02) throw new Error(`${speed}px/s rate failed: measured=${md}, expected=${expected}`);
  console.log(`PASS ${speed}px/s: main=${md.toFixed(2)}px mini=${fd.toFixed(2)}px delta=${(parity * 100).toFixed(2)}%`);
}

// v1.0 spacing contract: use the rendered width only when laying out the
// follower. A resize/font-width change may re-align it, but the correction is
// absolute from the leader and therefore cannot accumulate into a long blank gap.
{
  const e = makeEngine(20);
  e.nodes.a.visualWidth = 265;
  e.nodes.a.offsetWidth = 220;
  e.nodes.a.scrollWidth = 220;
  e.frame(0);
  if (typeof e.window.onresize !== 'function') throw new Error('resize re-align hook missing');
  e.window.onresize();
  const span = Math.max(e.nodes.a.offsetWidth, e.nodes.a.scrollWidth, e.nodes.a.visualWidth + 20);
  let gap = e.nodes.b.x() - (e.nodes.a.x() + span);
  if (Math.abs(gap - 18) > 0.01) throw new Error(`placement gap failed: ${gap}`);
  for (let i = 1; i <= 600; i++) e.frame(i * (1000 / 60));
  gap = e.nodes.b.x() - (e.nodes.a.x() + Math.max(e.nodes.a.offsetWidth, e.nodes.a.scrollWidth, e.nodes.a.visualWidth + 20));
  if (Math.abs(gap - 18) > 0.01) throw new Error(`gap drifted after animation: ${gap}`);
  console.log(`PASS v1.0 placement-only spacing: gap=${gap.toFixed(2)}px`);
}
