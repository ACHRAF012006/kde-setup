// Coordinates share rounded boundaries, including on odd-sized displays.
function layout(a,n) {
    const W=a.width, H=a.height, m=Math.round(W/2), h=Math.round(H/2);
    const s=Math.round(W*17/64), r=W-s;
    function box(x,y,u,v) { return {x:a.x+x,y:a.y+y,width:u-x,height:v-y}; }
    switch(n) {
    case 1: return [box(0,0,W,H)];
    case 2: return [box(0,0,m,H),box(m,0,W,H)];
    case 3: return [box(s,0,r,H),box(0,0,s,H),box(r,0,W,H)];
    case 4: return [box(0,0,m,h),box(m,0,W,h),box(0,h,m,H),box(m,h,W,H)];
    case 5: return [box(s,0,r,H),box(0,0,s,h),box(r,0,W,h),box(0,h,s,H),box(r,h,W,H)];
    default: return [];
    }
}
let enabled=true, order=[], floating=new Set(), tiles=new Map();
const timer=new QTimer();
timer.singleShot=true;
function queue() { if (enabled) timer.start(100); }
function id(w) { return w.internalId.toString(); }
function candidate(w) {
    return w.normalWindow && w.resizeable && !w.specialWindow && !w.transient &&
        !w.dialog && !w.onAllDesktops && w.desktops.length===1 &&
        !w.skipTaskbar && !w.pictureInPicture && !/^(picture.in.picture|incrustation vidéo)$/i.test(w.caption);
}
function fits(w,b) {
    return w.minSize.width<=b.width && w.minSize.height<=b.height &&
        w.maxSize.width>=b.width && w.maxSize.height>=b.height;
}
function assign(group) {
    // Prefer opening order. Try other positions if an app needs the wide column.
    const rects=layout(workspace.clientArea(KWin.MaximizeArea,group[0]),group.length);
    const slots=[];
    function solve(i) {
        if (i===group.length) return true;
        for (let j=0;j<rects.length;j++) {
            if (!slots.includes(j) && fits(group[i],rects[j])) {
                slots.push(j);
                if (solve(i+1)) return true;
                slots.pop();
            }
        }
        return false;
    }
    return solve(0) ? slots.map(j=>rects[j]) : null;
}
function tile() {
    if (!enabled) return;
    const groups=new Map();
    if (order.some(w=>w.move || w.resize)) return;
    tiles.clear();
    for (const w of order) {
        if (!candidate(w) || floating.has(id(w)) || w.minimized) continue;
        const key=w.desktops[0].id+"@"+w.output.name;
        if (!groups.has(key)) groups.set(key,[]);
        groups.get(key).push(w);
    }
    for (const group of groups.values()) {
        if (group.some(w=>w.move || w.resize)) continue;
        // Keep maximized and fullscreen windows in their slots until restored.
        if (group.length>5) {
            const all=workspace.desktops.slice();
            let num=all.length+1;
            while (all.some(d=>d.name==="Desktop "+num)) num++;
            workspace.createDesktop(all.length,"Desktop "+num);
            const d=workspace.desktops[all.length];
            if (d) {
                for (const w of group.slice(5,10)) {
                    const follow=workspace.activeWindow===w;
                    w.desktops=[d];
                    if (!w.desktops.some(t=>t.id===d.id)) floating.add(id(w));
                    if (follow && w.desktops.some(t=>t.id===d.id)) workspace.currentDesktop=d;
                }
            }
            group.length=5;
        }
        let boxes=assign(group);
        while (!boxes && group.length>1) {
            // Leave a size-constrained window floating if no arrangement fits.
            const test=layout(workspace.clientArea(KWin.MaximizeArea,group[0]),group.length);
            const bad=group.findIndex(w=>!test.some(b=>fits(w,b)));
            group.splice(bad<0 ? group.length-1 : bad,1);
            boxes=assign(group);
        }
        if (!boxes) continue;
        group.forEach((w,i)=>{
            const b=boxes[i], g=w.frameGeometry;
            tiles.set(id(w),b);
            if (w.fullScreen || w.maximizeMode!==0) return;
            if (g.x!==b.x || g.y!==b.y || g.width!==b.width || g.height!==b.height)
                w.frameGeometry=b;
        });
    }
}
timer.timeout.connect(tile);
function swap(a,b) {
    const i=order.indexOf(a), j=order.indexOf(b);
    if (i<0 || j<0) return;
    order[i]=b; order[j]=a;
    queue();
}
function neighbors(w) {
    return order.filter(v=>v!==w && tiles.has(id(v)) && v.output===w.output &&
        v.desktops.length && w.desktops.length && v.desktops[0].id===w.desktops[0].id);
}
function navigate(dx,dy,exchange) {
    const w=workspace.activeWindow;
    if (!enabled || !w || !tiles.has(id(w))) return;
    const a=tiles.get(id(w));
    let best=null, score=Infinity;
    for (const v of neighbors(w)) {
        const b=tiles.get(id(v));
        const x=b.x-a.x+(b.width-a.width)/2, y=b.y-a.y+(b.height-a.height)/2;
        if (x*dx+y*dy<=0) continue;
        const distance=Math.abs(x*dx+y*dy)+2*Math.abs(x*dy-y*dx);
        if (distance<score) { score=distance; best=v; }
    }
    if (best) {
        if (exchange) swap(w,best);
        else workspace.activeWindow=best;
    }
}
function watch(w) {
    if (!w.normalWindow || order.includes(w)) return;
    order.push(w);
    let dragging=false;
    // A window arriving on another desktop takes the next available slot.
    w.desktopsChanged.connect(()=>{
        const i=order.indexOf(w);
        if (i<0) return;
        order.splice(i,1);
        order.push(w);
        queue();
    });
    w.interactiveMoveResizeStarted.connect(()=>{dragging=w.move;});
    w.interactiveMoveResizeFinished.connect(()=>{
        if (enabled && dragging && tiles.has(id(w))) {
            const p=workspace.cursorPos;
            const target=neighbors(w).find(v=>{
                const b=tiles.get(id(v));
                return p.x>=b.x && p.x<b.x+b.width && p.y>=b.y && p.y<b.y+b.height;
            });
            if (target) swap(w,target);
        }
        dragging=false;
        queue();
    });
    for (const signal of [w.minimizedChanged,w.fullScreenChanged,w.maximizedChanged,
        w.outputChanged,w.minSizeChanged,w.maxSizeChanged])
        if (signal) signal.connect(queue);
    queue();
}
workspace.windowAdded.connect(w=>{
    watch(w);
    // An app can reopen maximized from its last session.
    if (enabled && candidate(w) && !w.fullScreen && w.maximizeMode!==0)
        w.setMaximize(false,false);
});
workspace.windowRemoved.connect(w=>{
    const i=order.indexOf(w);
    if (i<0) return;
    order.splice(i,1);
    floating.delete(id(w)); tiles.delete(id(w)); queue();
});
workspace.currentDesktopChanged.connect(queue);
workspace.virtualScreenSizeChanged.connect(queue);
// Retain existing complete layouts on script reload.
const initial=new Map();
workspace.windowList().forEach(w=>{
    watch(w);
    if (!candidate(w) || w.minimized) return;
    const key=w.desktops[0].id+"@"+w.output.name;
    if (!initial.has(key)) initial.set(key,[]);
    initial.get(key).push(w);
});
for (const group of initial.values()) {
    const rects=layout(workspace.clientArea(KWin.MaximizeArea,group[0]),group.length);
    const sorted=rects.map(b=>group.find(w=>{
        const g=w.frameGeometry;
        return g.x===b.x && g.y===b.y && g.width===b.width && g.height===b.height;
    }));
    if (sorted.length===group.length && sorted.every(Boolean)) {
        const indices=group.map(w=>order.indexOf(w));
        indices.forEach((i,j)=>order[i]=sorted[j]);
    }
}
initial.clear();
registerShortcut("FiveToggle","Pause or resume Five Tiles","Meta+T",()=>{
    enabled=!enabled;
    if (enabled) queue(); else {timer.stop(); tiles.clear();}
});
registerShortcut("FiveFloat","Float or tile active window","Meta+Shift+F",()=>{
    const w=workspace.activeWindow;
    if (!enabled || !w || !candidate(w)) return;
    if (floating.has(id(w))) floating.delete(id(w)); else floating.add(id(w));
    queue();
});
for (const [dir,x,y] of [["Left",-1,0],["Right",1,0],["Up",0,-1],["Down",0,1]]) {
    registerShortcut("FiveFocus"+dir,"Focus tile "+dir,"Meta+"+dir,()=>navigate(x,y,false));
    registerShortcut("FiveSwap"+dir,"Swap tile "+dir,"Meta+Shift+"+dir,()=>navigate(x,y,true));
}
