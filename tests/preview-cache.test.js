// Tests for the real JavaScript functions in the QML files. No compositor required.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const read = file => fs.readFileSync(path.join(__dirname, "..", file), "utf8");
const serviceQml = read("Service.qml");
const workerQml = read("WindowPreviewCache.qml");
const overviewQml = read("WindowOverview.qml");
function section(src, start, end) {
  const a = src.indexOf(start), b = src.indexOf(end, a + start.length);
  assert(a >= 0 && b > a, "QML section must exist: " + start);
  return src.slice(a, b);
}
let count = 0;
function test(name, fn) { fn(); count++; console.log("PASS " + name); }
let clock = 0;
const service = { previewCacheEnabled: true, overviewEnabled: true, previewCache: {},
  previewCacheLimit: 32, applyClickFocus() {} };
const Hyprland = { toplevels: {values: []}, activeToplevel: null };
const screen = { name: "eDP-1", x: 0, y: 0, width: 1536, height: 864 };
const Quickshell = { screens: [screen] };
const ctx = vm.createContext({ service, Hyprland, Quickshell, Date: {now: () => ++clock}, console });
vm.runInContext([
  section(serviceQml, "  function readPreferences(", "  // Native input policy:"),
  section(serviceQml, "  function normalizedAddress(", "  // Omarchy's Hyprland build"),
  section(serviceQml, "  function screenForMonitor(", "  // Quickshell's Hyprland module"),
  section(serviceQml, "  function rememberPreview(", "  function toggleOverview(")
].join("\n"), ctx);
for (const n of ["readPreferences","normalizedAddress","screenForMonitor","rememberPreview","forgetPreview","cachedPreview","windowOnScreen","overviewEntries"]) service[n] = ctx[n];
function windowFor(n, x=10, ws=1) {
  return {address: n.toString(16), title: "Window "+n, workspace: {id:ws, active:true},
    monitor: {name:screen.name}, lastIpcObject: {mapped:true, hidden:false, at:[x,38], size:[720,800], class:"app"}};
}
function frame(n) { return {url:"itemgrab://"+n}; }
const a = windowFor(1), b = windowFor(2, 2000), c = windowFor(3,-900), d = windowFor(4,1500), e = windowFor(5,0,2);
Hyprland.toplevels.values = [a,b,c,d,e]; Hyprland.activeToplevel = a;
test("screen intersection and offscreen windows", () => {
  assert(service.windowOnScreen(a)); assert(!service.windowOnScreen(b)); assert(!service.windowOnScreen(c)); assert(service.windowOnScreen(d));
  a.lastIpcObject.hidden = true; assert(!service.windowOnScreen(a)); a.lastIpcObject.hidden = false;
});
test("cache retains original RAM result when window scrolls offscreen", () => {
  const result = frame(1); service.rememberPreview(a,result); a.lastIpcObject.at[0]=-1000;
  assert.equal(service.cachedPreview(a),result); assert(!service.windowOnScreen(a));
});
test("overview includes all current-workspace windows, selects active and supplies cached result", () => {
  const entries = service.overviewEntries(1);
  assert.equal(entries.length,4); assert.equal(entries[0].address,"0x1"); assert(entries[0].selected);
  assert(entries[0].cachedPreview); assert(!entries[0].onScreen); assert(entries.some(v=>v.address==="0x4" && v.onScreen));
  assert(!entries.some(v=>v.address==="0x5"));
});
test("close clears cache, late result for removed object ignored", () => {
  service.forgetPreview("1"); assert.equal(service.cachedPreview(a),null);
  Hyprland.toplevels.values = [b,c,d,e]; service.rememberPreview(a,frame(2)); assert.equal(service.cachedPreview(a),null);
});
test("recycled address never displays previous window", () => {
  service.rememberPreview(b,frame(3)); const replacement = windowFor(2);
  assert.equal(service.cachedPreview(replacement),null);
  Hyprland.toplevels.values = [replacement,c,d,e]; service.rememberPreview(c,frame(4));
  assert(!service.previewCache["0x2"]);
});
test("bounded eviction and refresh of recently used window", () => {
  const windows=Array.from({length:34},(_,i)=>windowFor(i+100));
  Hyprland.toplevels.values=windows; service.previewCache={};
  for (const w of windows.slice(0,32)) service.rememberPreview(w,frame(w.address));
  service.rememberPreview(windows[0],frame("refreshed"));
  for (const w of windows.slice(32)) service.rememberPreview(w,frame(w.address));
  assert.equal(Object.keys(service.previewCache).length,32);
  assert.equal(service.cachedPreview(windows[0]).url,"itemgrab://refreshed");
  assert.equal(service.cachedPreview(windows[1]),null); assert.equal(service.cachedPreview(windows[2]),null);
});
test("disabled cache clears memory and blocks incoming result; default enabled", () => {
  service.readPreferences('{"previewCacheEnabled":false}');
  assert.equal(Object.keys(service.previewCache).length,0);
  service.rememberPreview(Hyprland.toplevels.values[0],frame(99)); assert.equal(Object.keys(service.previewCache).length,0);
  service.readPreferences("{}"); assert(service.previewCacheEnabled);
  service.rememberPreview(Hyprland.toplevels.values[0],frame(100));
  service.readPreferences('{"overviewEnabled":false}'); assert.equal(Object.keys(service.previewCache).length,0);
});
let callback, accepted=true, saves=[], activeTimer=false;
const timeout={restart(){activeTimer=true},stop(){activeTimer=false}};
const capture={hasContent:false,width:480,height:270,grabToImage(cb,size){callback=cb;assert.equal(size.width,480);assert.equal(size.height,270);return accepted;}};
const worker={toplevel:{wayland:{}},savePreview:(w,r)=>saves.push([w,r]),currentSource:null,busy:false,grabbing:false,generation:0};
const wc=vm.createContext({worker,timeout,capture,Qt:{size:(width,height)=>({width,height})}});
vm.runInContext(section(workerQml,"  function finish()","  ScreencopyView {"),wc);
for(const key of ["toplevel","savePreview","currentSource","busy","grabbing","generation"])Object.defineProperty(wc,key,{get:()=>worker[key],set:v=>{worker[key]=v}});
for(const n of ["finish","requestFrame","grabFrame"])worker[n]=wc[n];
test("worker takes one still, avoids duplicate request, releases source after success",()=>{
  worker.requestFrame(); assert(worker.busy && activeTimer); const gen=worker.generation;
  worker.requestFrame(); assert.equal(worker.generation,gen);
  capture.hasContent=true; worker.grabFrame(); const cb=callback; worker.grabFrame(); assert.equal(callback,cb);
  const result=frame(5); cb(result); assert.equal(saves.length,1); assert.equal(saves[0][1],result);
  assert(!worker.busy && !activeTimer); assert.equal(worker.currentSource,null);
});
test("late callback after timeout cannot overwrite a newer frame",()=>{
  worker.requestFrame(); worker.grabFrame(); const late=callback; worker.finish(); worker.requestFrame(); worker.grabFrame();
  late(frame(6)); assert.equal(saves.length,1); assert(worker.busy); callback(frame(7)); assert.equal(saves.length,2);
});
test("worker drops results after target changes",()=>{
  worker.requestFrame(); worker.grabFrame(); worker.toplevel={wayland:{}}; callback(frame(8));
  assert.equal(saves.length,2); assert(!worker.busy);
});
test("failed grab releases resources, next request can succeed",()=>{
  accepted=false; worker.requestFrame(); worker.grabFrame(); assert(!worker.busy && !activeTimer);
  accepted=true; worker.requestFrame(); worker.grabFrame(); callback(frame(9)); assert.equal(saves.length,3);
});
const ov=vm.createContext({});
vm.runInContext(section(overviewQml,"  function layoutTiles(","  Item {"),ov);
test("120 mixed-aspect grid layouts remain inside available space and do not overlap",()=>{
  for(const [width,height] of [[1488,780],[1920,1080],[800,600],[600,900],[320,240]]) {
    for(let n=1;n<=24;n++){
      const entries=Array.from({length:n},(_,i)=>({aspect:[0.6,0.9,1.77,2.4][i%4]}));
      const tiles=ov.layoutTiles(entries,width,height); assert.equal(tiles.length,n);
      for(let i=0;i<n;i++){
        const a=tiles[i]; assert(a.x>=-0.01 && a.y>=-0.01 && a.x+a.width<=width+0.01 && a.y+a.height<=height+0.01);
        for(let j=0;j<i;j++){const b=tiles[j];assert(a.x+a.width<=b.x||b.x+b.width<=a.x||a.y+a.height<=b.y||b.y+b.height<=a.y);}
      }
    }
  }
});
console.log(count+" test groups passed.");
