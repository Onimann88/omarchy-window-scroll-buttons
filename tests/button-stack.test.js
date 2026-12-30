// Tests for the real QML JavaScript geometry. No compositor required.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const qml = fs.readFileSync(path.join(__dirname, "..", "Service.qml"), "utf8");
const service = {circleRadius:14, circleSize:28, hoverPadding:5,
  buttonStep:32, hitSize:46, screenEdgeMargin:4, buttonOffset:64,
  previewCache:{}, applyClickFocus(){}};
const ctx=vm.createContext({service,console});
function section(start,end) {
  const a=qml.indexOf(start),b=qml.indexOf(end,a+start.length);
  assert(a>=0&&b>a); return qml.slice(a,b);
}
vm.runInContext(section("  function clamp(","\n  }")+"\n  }\n"+
  section("  function buttonStackGeometry(","  Process {")+
  section("  function readPreferences(","  // Native input policy:"),ctx);
for(const key of ["clamp","buttonStackGeometry","readPreferences"])service[key]=ctx[key];
const screen={x:0,y:0,width:1536,height:864};
const geo=(x,y,w,h,sc=screen)=>service.buttonStackGeometry({at:[x,y],size:[w,h]},sc);
let count=0;
function test(name,fn){fn();count++;console.log("PASS "+name);}
function check(g,sc=screen) {
  assert(g.left>=0 && g.top>=0);
  assert(g.left+g.width<=sc.width && g.top+g.height<=sc.height);
  assert(g.centerX-service.circleRadius>=g.left);
  assert(g.centerX+service.circleRadius<=g.left+g.width);
  assert(g.centerY-service.circleRadius>=g.top);
  assert(g.centerY+service.circleRadius+(g.showMax?service.buttonStep:0)<=g.top+g.height);
  assert.equal(g.width,service.hitSize);
  assert.equal(g.height,service.hitSize+(g.showMax?service.buttonStep:0));
}
test("normal window: 64px above hover region stays unobstructed; centers precisely on the window edge",()=>{
  const g=geo(20,38,729,814);check(g);assert(g.showMax);
  assert.equal(g.top,102);assert.equal(g.centerX,749);
  assert.equal(g.centerY,125);assert.equal(g.centerY+service.buttonStep,157);
});
test("fullscreen/right edge: both circles remain inside the screen",()=>{
  const g=geo(0,0,1536,864);check(g);assert(g.showMax);assert.equal(g.top,64);assert.equal(g.centerX,1518);
});
test("short window: move stack upwards only as far as necessary",()=>{
  const g=geo(500,500,500,115);check(g);assert(g.showMax);
  assert.equal(g.top+g.height,615);
  const tiny=geo(500,500,500,60);check(tiny);assert(!tiny.showMax);
  assert(tiny.top+tiny.height<=560);
});
test("secondary monitor and partly offscreen window",()=>{
  const sc={x:-1920,y:100,width:1920,height:1080};
  const g=geo(-1970,120,1050,900,sc);check(g,sc);assert(g.showMax);assert.equal(g.top,84);assert.equal(g.centerX,1000);
  const cropped=geo(-1500,50,1000,250,sc);check(cropped,sc);assert(cropped.showMax);
});
test("config offset range, rounding and defaults",()=>{
  for(const [input,expected] of [[40,40],[100,100],[64.4,64],[0,0],[240,240],[-5,64],[241,64],["80",64],[null,64]]){
    service.readPreferences(JSON.stringify({buttonOffset:input}));assert.equal(service.buttonOffset,expected);
    const g=geo(20,20,900,800);check(g);assert.equal(g.top,20+expected);
  }
  service.readPreferences("{}");assert.equal(service.buttonOffset,64);
});
test("close circle is first, size circle directly underneath; same x and original actions",()=>{
  const close=section("        id: circle\n","        id: maxCircle\n");
  const max=section("        id: maxCircle\n","      }\n    }\n  }");
  const x="x: cornerWindow.circleCenterX - cornerWindow.panelLeft - service.circleRadius";
  const y="y: cornerWindow.circleCenterY - cornerWindow.panelTop - service.circleRadius";
  assert(close.includes(x+"\n"));assert(max.includes(x+"\n"));
  assert(close.includes(y+"\n"));assert(max.includes(y+" + service.buttonStep\n"));
  assert(close.includes("onTapped: service.closeWindow(cornerWindow.modelData.address)"));
  assert(max.includes("onTapped: service.toggleColWidth("));
});
test("geometry matrix: 360 configurations including short windows and offsets",()=>{
  for(const offset of [0,40,64,100,240])for(const w of [120,500,1500])for(const h of [40,60,78,100,320,800])
  for(const sc of [screen,{x:1536,y:-100,width:1920,height:1080}])
  for(const gap of [0,12]){
    service.buttonOffset=offset;
    const g=geo(sc.x+sc.width-w-gap,sc.y+gap,w,h,sc);check(g,sc);
    if(h>=offset+g.height)assert.equal(g.top,gap+offset);
    assert.equal(g.centerX, Math.min(sc.width-service.circleRadius-service.screenEdgeMargin, sc.width-gap));
  }
});
test("edge alignment for interior windows at different gaps and monitor origins",()=>{
  const sc={x:-1920,y:100,width:1920,height:1080};
  for(const x of [-1900,-1600,-1200])for(const w of [120,400,700]) {
    const g=geo(x,300,w,400,sc);check(g,sc);assert.equal(g.centerX,x+w-sc.x);
  }
});
console.log(count+" test groups passed.");
