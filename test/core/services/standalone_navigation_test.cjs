const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const source = fs.readFileSync('web/or_app_standalone_navigation.js', 'utf8');

function fixture({standalone=true, pointer=true, zoom=1}={}) {
  const handlers = new Map();
  const set = (name) => {
    if (!handlers.has(name)) handlers.set(name, new Set());
    return handlers.get(name);
  };
  class Element {
    constructor(owner=false) { this.owner=owner; this.scrollWidth=this.clientWidth=390; }
    closest() { return this.owner ? this : null; }
  }
  const window = {
    PointerEvent: pointer ? class {} : undefined,
    visualViewport: {width:390, scale:zoom},
    addEventListener(name, cb) { set(name).add(cb); },
    removeEventListener(name, cb) { set(name).delete(cb); },
    dispatchEvent() {},
  };
  let styled=0;
  vm.runInNewContext(source, {
    window, Element, Event: class {},
    matchMedia: () => ({matches:standalone}), navigator:{},
    getComputedStyle: () => ({overflowX:'auto'}),
    performance:{now:()=>20},
    document:{ visibilityState:'visible', addEventListener:window.addEventListener,
      documentElement:{classList:{add:()=>styled++},clientWidth:390} },
  });
  function dispatch(name, touches, {target=new Element(), cancelable=true}={}) {
    let prevented=false;
    for(const cb of [...set(name)]) {
      cb({touches, cancelable, composedPath:()=>[target],
        preventDefault(){prevented=true;}});
    }
    return prevented;
  }
  const touch=(x,y,id=1)=>({clientX:x,clientY:y,identifier:id});
  return {dispatch,touch,Element,set, get styled(){return styled;}};
}

test('only horizontal inward gestures from either edge are canceled', () => {
  const {dispatch,touch,set}=fixture();
  for (const [from,to] of [[4,25],[386,362]]) {
    assert.equal(dispatch('touchstart',[touch(from,100)]),false);
    assert.equal(set('touchmove').size,1);
    assert.equal(dispatch('touchmove',[touch(to,102)]),true);
    dispatch('touchend',[]);
    assert.equal(set('touchmove').size,0);
  }
  for (const [x,y] of [[14,102],[6,120],[-15,100],[20,116]]) {
    dispatch('touchstart',[touch(4,100)]);
    assert.equal(dispatch('touchmove',[touch(x,y)]),false);
    dispatch('touchcancel',[]);
  }
  dispatch('touchstart',[touch(150,100)]);
  assert.equal(set('touchmove').size,0);
});

test('editable or owned gestures, horizontal scrollers, pinch and noncancelable events remain available', () => {
  const {dispatch,touch,Element,set}=fixture();
  const scroll=new Element();
  scroll.scrollWidth=650;
  for (const target of [new Element(true),scroll]) {
    dispatch('touchstart',[touch(5,100)],{target});
    assert.equal(set('touchmove').size,0);
  }
  dispatch('touchstart',[touch(5,100)]);
  assert.equal(dispatch('touchmove',[touch(25,100),touch(80,100,2)]),false);
  assert.equal(set('touchmove').size,0);
  dispatch('touchstart',[touch(5,100)]);
  assert.equal(dispatch('touchmove',[touch(25,100)],{cancelable:false}),false);
});

test('ordinary tabs and older touch-only engines retain their existing input path', () => {
  for (const config of [{standalone:false},{pointer:false},{zoom:2}]) {
    const f=fixture(config);
    f.dispatch('touchstart',[f.touch(5,100)]);
    assert.equal(f.set('touchmove').size,0);
    assert.equal(f.styled,config.standalone===false?0:1);
  }
});
