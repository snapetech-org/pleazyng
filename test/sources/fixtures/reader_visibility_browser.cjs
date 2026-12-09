// Real DOM/layout tests for the shipped comic, EPUB and browser-shell owners.
const {test,before,after}=require('node:test');
const assert=require('node:assert/strict');
const http=require('node:http');
const fs=require('node:fs');
const path=require('node:path');
const {chromium}=require(process.env.PLEZY_PLAYWRIGHT_PATH || '../../../tools/reader-tests/node_modules/playwright');
const root=path.resolve(__dirname,'../../..');
const art='<svg xmlns="http://www.w3.org/2000/svg" width="800" height="1200"><rect width="800" height="1200" fill="#416080"/></svg>';
const container='<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container" version="1.0"><rootfiles><rootfile full-path="EPUB/book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>';
const chapter=fixed=>`<html xmlns="http://www.w3.org/1999/xhtml" xmlns:xlink="http://www.w3.org/1999/xlink"><head><title>Memory fixture</title>${fixed?'<meta name="viewport" content="width=800,height=1200"/>':''}<style>body{margin:20px;background-image:url(pic.svg)}img{max-width:100%}p{line-height:1.5}</style></head><body><p id="target">The lighthouse remains at the same reading position.</p><img src="pic.svg" width="240" height="360"/><p>Annotations and reader settings must survive suspension.</p>${fixed?'':Array.from({length:30},(_,i)=>`<p>Paragraph ${i}. Reading continues beyond the image and preserves its text range.</p>`).join('')}</body></html>`;
function files(fixed){return {
    'META-INF/container.xml':container,
    'EPUB/book.opf':`<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="id">fixture</dc:identifier><dc:title>Memory fixture</dc:title><dc:language>en</dc:language>${fixed?'<meta property="rendition:layout">pre-paginated</meta>':''}</metadata><manifest><item id="one" href="one.xhtml" media-type="application/xhtml+xml"/><item id="two" href="two.xhtml" media-type="application/xhtml+xml"/><item id="three" href="three.xhtml" media-type="application/xhtml+xml"/><item id="pic" href="pic.svg" media-type="image/svg+xml"/></manifest><spine><itemref idref="one"/><itemref idref="two"/><itemref idref="three"/></spine></package>`,
    'EPUB/one.xhtml':chapter(fixed),'EPUB/two.xhtml':chapter(fixed),'EPUB/three.xhtml':chapter(fixed).replace(/<img[^>]+\/>/,''),'EPUB/pic.svg':art,
};}
const options={title:'Memory fixture',interfaceLocale:'en',settings:{comicMode:'paged',spread:'single',zoom:'fit-page',fontSize:20,lineHeight:1.5,columns:1,background:'#171717',foreground:'#eeeeee'},
    labels:{close:'Close',toc:'Contents',thumbnails:'Thumbnails',next:'Next',prev:'Previous',imagePage:'Page',settings:'Settings'}};
let server,browser,base;
before(async()=>{
    server=http.createServer((request,response)=>{
        const route=new URL(request.url,'http://fixture').pathname;
        if(route.startsWith('/assets/reader/') && !route.includes('..')){
            response.setHeader('Content-Type','application/javascript');response.end(fs.readFileSync(path.join(root,route)));return;
        }
        if(route.endsWith('.svg')){response.setHeader('Content-Type','image/svg+xml');response.end(art);return;}
        const kind=route.split('/')[1],book=files(kind==='fixed');
        if(route.endsWith('/manifest.json')){
            response.setHeader('Content-Type','application/json');
            response.end(JSON.stringify(kind==='comic'?{comic:true,files:{},comicDocument:{direction:'ltr',metadata:{},pages:Array.from({length:24},(_,i)=>({name:`page${i}.svg`,width:800,height:1200,frames:[[0,0,400,600],[400,600,800,1200]]}))}}:{files:Object.fromEntries(Object.entries(book).map(([name,text])=>[name,Buffer.byteLength(text)]))}));return;
        }
        if(route.includes('/book/')){
            const name=decodeURIComponent(route.split('/book/')[1]);
            response.setHeader('Content-Type',name.endsWith('.svg')?'image/svg+xml':'application/xml');
            response.end(book[name]??art);return;
        }
        response.setHeader('Content-Type','text/html');
        response.end(`<html><head><style>html,body{margin:0;width:100%;height:100%}foliate-view,comic-view{height:100%}</style></head><body><script>
            window.events=[];window.flutter_inappwebview={callHandler:async(_,data)=>events.push(data)};
            window.WebSocket=class extends EventTarget{constructor(){super();queueMicrotask(()=>this.dispatchEvent(new Event('open')));}send(data){events.push(JSON.parse(data));}close(){this.dispatchEvent(new Event('close'));}};
            </script><script type="module">${kind==='helpers'?'import {ImageResidency} from "/assets/reader/image-residency.js";window.residency=new ImageResidency();':'import "/assets/reader/reader.js";'}</script></body></html>`);
    });
    await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));base=`http://127.0.0.1:${server.address().port}`;
    browser=await chromium.launch({executablePath:process.env.PLEZY_CHROME_PATH,headless:true,args:['--no-sandbox']});
});
after(async()=>{await browser?.close();if(server)await new Promise(resolve=>server.close(resolve));});
async function fixture(kind,run){
    const page=await browser.newPage({viewport:{width:800,height:900}}),errors=[];
    page.on('pageerror',error=>errors.push(error.message));
    try{
        await page.goto(`${base}/${kind}/index.html${kind==='comic'?'?external=1':''}`);
        await page.waitForFunction(kind==='helpers'?()=>window.residency:()=>window.publication && events.some(e=>e.type==='engineReady'));
        if(kind!=='helpers'){await page.evaluate(options=>publication.open(options),options);await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));}
        await run(page);assert.deepEqual(errors,[]);
    }finally{await page.close();}
}

test('HTML/picture/SVG/CSS sources release while geometry, selection and attributes survive',async()=>fixture('helpers',async page=>{
    await page.evaluate(()=>{
        document.body.insertAdjacentHTML('beforeend',`<section id="images" style="background-image:url(/art.svg)!important"><p id="text">Keep this selected text.</p><img id="plain" src="/art.svg" style="width:160px;height:240px"/><picture><source srcset="/art.svg 1x"/><img id="picture" width="160" height="240"/></picture><svg xmlns="http://www.w3.org/2000/svg" width="160" height="240"><image href="/art.svg" width="160" height="240"/></svg></section>`);
        const range=document.createRange();range.selectNodeContents(document.querySelector('#text'));getSelection().addRange(range);
    });
    await page.waitForFunction(()=>[...document.images].every(img=>img.complete&&img.naturalWidth));
    const before=await page.evaluate(()=>({box:document.querySelector('#images').getBoundingClientRect().toJSON(),style:document.querySelector('#plain').style.cssText,selection:getSelection().toString()}));
    await page.evaluate(()=>residency.setVisible(document,false));
    const hidden=await page.evaluate(()=>({box:document.querySelector('#images').getBoundingClientRect().toJSON(),sources:document.querySelectorAll('img[src],img[srcset],source[srcset],image[href]').length,background:getComputedStyle(document.querySelector('#images')).backgroundImage,selection:getSelection().toString()}));
    assert.equal(hidden.sources,0);assert.equal(hidden.background,'none');assert.deepEqual(hidden.box,before.box);assert.equal(hidden.selection,before.selection);
    await page.evaluate(()=>residency.setVisible(document,true));
    await page.waitForFunction(()=>[...document.images].every(img=>img.complete&&img.naturalWidth&&getComputedStyle(img).visibility==='visible'));
    assert.deepEqual(await page.evaluate(()=>({box:document.querySelector('#images').getBoundingClientRect().toJSON(),style:document.querySelector('#plain').style.cssText,selection:getSelection().toString()})),before);
    assert.match(await page.evaluate(()=>getComputedStyle(document.querySelector('#images')).backgroundImage),/art\.svg/);
    assert.equal(await page.locator('#images').evaluate(element=>element.style.getPropertyPriority('background-image')),'important');
    assert.equal(await page.locator('source').getAttribute('srcset'),'/art.svg 1x');
    assert.equal(await page.locator('svg image').getAttribute('href'),'/art.svg');
}));

test('an old cached-image callback cannot cancel a newer pending restore',async()=>fixture('helpers',async page=>{
    await page.evaluate(()=>{document.body.innerHTML='<img src="/art.svg" style="width:160px;height:240px"/>';});
    await page.waitForFunction(()=>document.images[0].complete&&document.images[0].naturalWidth);
    assert.equal(await page.evaluate(()=>{
        const img=document.images[0],queued=[],original=window.queueMicrotask;
        let cached=true;
        Object.defineProperty(img,'complete',{configurable:true,get:()=>cached});
        Object.defineProperty(img,'naturalWidth',{configurable:true,get:()=>800});
        window.queueMicrotask=callback=>queued.push(callback);
        try{
            residency.setVisible(document,false);residency.setVisible(document,true);
            residency.setVisible(document,false);cached=false;residency.setVisible(document,true);
            if(queued.length!==1)throw Error('Cached-completion fixture did not run');
            queued.shift()();img.dispatchEvent(new Event('load'));
            return getComputedStyle(img).visibility;
        }finally{window.queueMicrotask=original;delete img.complete;delete img.naturalWidth;}
    }),'visible');
}));

test('a stale image completion cannot reattach a source or undo the latest suspension',async()=>fixture('helpers',async page=>{
    await page.evaluate(()=>{document.body.innerHTML='<img src="/art.svg" style="width:160px;height:240px"/>';});
    await page.waitForFunction(()=>document.images[0].complete&&document.images[0].naturalWidth);
    await page.evaluate(()=>{
        residency.setVisible(document,false);residency.setVisible(document,true);residency.setVisible(document,false);
        document.images[0].dispatchEvent(new Event('load'));
    });
    await page.waitForTimeout(30);
    assert.equal(await page.locator('img').getAttribute('src'),null);
    assert.equal(await page.locator('img').evaluate(img=>getComputedStyle(img).visibility),'hidden');
    await page.evaluate(()=>residency.setVisible(document,true));
    await page.waitForFunction(()=>document.images[0].naturalWidth&&getComputedStyle(document.images[0]).visibility==='visible');
}));

test('comic suspension retains pan, panel crop and strip position without loading hidden pages',async()=>fixture('comic',async page=>{
    await page.evaluate(()=>{window.reader=document.querySelector('comic-view');publication.zoom('actual');publication.pan({x:0,y:180});});
    await page.waitForFunction(()=>reader.stage.querySelector('img')?.naturalWidth);
    const pan=await page.evaluate(()=>reader.viewport.scrollTop);
    await page.evaluate(()=>publication.visibility(false));
    assert.equal(await page.evaluate(()=>reader.stage.querySelectorAll('img').length),0);
    await page.evaluate(()=>publication.visibility(true));
    assert.equal(await page.evaluate(()=>reader.viewport.scrollTop),pan);
    await page.evaluate(async()=>{await publication.settings({comicMode:'panels',zoom:'fit-page'});publication.next();});
    const crop=await page.evaluate(()=>({panel:reader.panel,left:reader.stage.querySelector('img').style.left,top:reader.stage.querySelector('img').style.top}));
    await page.evaluate(()=>{publication.visibility(false);publication.visibility(true);});
    assert.deepEqual(await page.evaluate(()=>({panel:reader.panel,left:reader.stage.querySelector('img').style.left,top:reader.stage.querySelector('img').style.top})),crop);
    await page.evaluate(async()=>{await publication.settings({comicMode:'webtoon'});publication.page(6);reader.viewport.scrollTop+=reader.stage.children[5].offsetHeight*.35;reader.scrolled();});
    const anchor=await page.evaluate(()=>({index:reader.index,offset:reader.offset,scroll:reader.viewport.scrollTop}));
    await page.evaluate(()=>publication.visibility(false));
    await page.setViewportSize({width:600,height:800});
    await page.evaluate(()=>{reader.window();reader.scrolled();});
    assert.equal(await page.evaluate(()=>reader.stage.querySelectorAll('img').length),0);
    await page.evaluate(()=>publication.visibility(true));
    assert.deepEqual(await page.evaluate(()=>({index:reader.index,offset:reader.offset})),{index:anchor.index,offset:anchor.offset});
    // The rotated viewport intersects two pages, plus two neighbors each side.
    assert.ok(await page.evaluate(()=>reader.stage.querySelectorAll('img').length)<=6);
    await page.evaluate(()=>{publication.visibility(false);publication.page(12);});
    assert.equal(await page.evaluate(()=>reader.stage.querySelectorAll('img').length),0);
    await page.evaluate(()=>publication.visibility(true));
    assert.equal(await page.evaluate(()=>reader.index),11);
}));

for(const kind of ['reflow','fixed'])test(`${kind} EPUB keeps its DOM, CFI, annotation and settings across suspension`,async()=>fixture(kind,async page=>{
    await page.waitForFunction(()=>document.querySelector('foliate-view').renderer.getContents().every(({doc})=>[...doc.images].every(img=>img.complete&&img.naturalWidth)));
    const before=await page.evaluate(async()=>{
        window.view=document.querySelector('foliate-view');window.originalDoc=view.renderer.getContents()[0].doc;
        const range=originalDoc.createRange();range.selectNodeContents(originalDoc.querySelector('#target'));
        const cfi=view.getCFI(0,range);await publication.annotate({value:cfi,note:'Keep note',color:'#c9b77e'});
        return {cfi:view.lastLocation.cfi,settings:JSON.stringify(readerOptions.settings),overlays:view.renderer.getContents()[0].overlayer.element.children.length};
    });
    await page.evaluate(()=>publication.visibility(false));
    await page.waitForTimeout(30);
    assert.equal(await page.evaluate(()=>originalDoc.querySelectorAll('img[src]').length),0);
    assert.equal(await page.evaluate(()=>view.renderer.getContents()[0].doc===originalDoc),true);
    await page.evaluate(()=>publication.visibility(true));
    await page.waitForFunction(()=>[...originalDoc.images].every(img=>img.complete&&img.naturalWidth&&getComputedStyle(img).visibility==='visible'));
    assert.deepEqual(await page.evaluate(()=>({cfi:view.lastLocation.cfi,settings:JSON.stringify(readerOptions.settings),overlays:view.renderer.getContents()[0].overlayer.element.children.length})),before);
    await page.evaluate(async()=>{publication.visibility(false);await publication.goTo('EPUB/two.xhtml');});
    assert.equal(await page.evaluate(()=>view.renderer.getContents().reduce((n,{doc})=>n+doc.querySelectorAll('img[src]').length,0)),0);
    await page.evaluate(()=>publication.visibility(true));
    await page.waitForFunction(()=>view.renderer.getContents().every(({doc})=>[...doc.images].every(img=>img.complete&&img.naturalWidth)));
    await page.evaluate(async()=>{publication.visibility(false);await publication.goTo('EPUB/three.xhtml');});
    assert.equal(await page.evaluate(()=>view.renderer.getContents()[0].doc.images.length),0);
    const resumed=await page.evaluate(()=>{publication.visibility(true);return {actual:view.lastLocation.cfi,published:events.filter(event=>event.type==='location').at(-1).cfi};});
    assert.equal(resumed.published,resumed.actual);
}));

test('document visibility and pagehide combine with host visibility without reopening a hidden reader',async()=>fixture('comic',async page=>{
    await page.evaluate(()=>{Object.defineProperty(document,'hidden',{configurable:true,value:true});document.dispatchEvent(new Event('visibilitychange'));});
    assert.equal(await page.locator('comic-view').evaluate(reader=>reader.stage.querySelectorAll('img').length),0);
    await page.evaluate(()=>{publication.visibility(false);Object.defineProperty(document,'hidden',{configurable:true,value:false});document.dispatchEvent(new Event('visibilitychange'));});
    assert.equal(await page.locator('comic-view').evaluate(reader=>reader.stage.querySelectorAll('img').length),0);
    await page.evaluate(()=>publication.visibility(true));
    assert.equal(await page.locator('comic-view').evaluate(reader=>reader.stage.querySelectorAll('img').length),1);
    await page.evaluate(()=>window.dispatchEvent(new PageTransitionEvent('pagehide')));
    assert.equal(await page.locator('comic-view').evaluate(reader=>reader.stage.querySelectorAll('img').length),0);
}));

test('thumbnail dialogs unload while hidden and release images entirely when closed',async()=>fixture('comic',async page=>{
    await page.getByRole('button',{name:'Thumbnails',exact:true}).click();
    assert.equal(await page.locator('dialog img').count(),8);
    await page.evaluate(()=>publication.visibility(false));
    assert.equal(await page.locator('dialog img[src]').count(),0);
    assert.equal(await page.locator('dialog[open]').count(),1);
    await page.evaluate(()=>publication.visibility(true));
    assert.equal(await page.locator('dialog img[src]').count(),8);
    await page.getByRole('button',{name:'Close',exact:true}).click();
    await page.waitForFunction(()=>document.querySelector('dialog').childElementCount===0);
    assert.equal(await page.locator('dialog img').count(),0);
    await page.getByRole('button',{name:'Thumbnails',exact:true}).click();
    assert.equal(await page.locator('dialog img').count(),8);
}));
