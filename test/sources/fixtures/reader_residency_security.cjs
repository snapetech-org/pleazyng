// Uses the production PublicationServer, sanitizer and CSP. The hostile image
// endpoint is a second test-owned loopback server, never an external service.
const assert=require('node:assert/strict');
const {chromium}=require(process.env.PLEZY_PLAYWRIGHT_PATH || '../../../tools/reader-tests/node_modules/playwright');
(async()=>{
    const browser=await chromium.launch({executablePath:process.env.PLEZY_CHROME_PATH,headless:true,args:['--no-sandbox']});
    try{
        const page=await browser.newPage({viewport:{width:1000,height:900}}),errors=[];
        page.on('pageerror',error=>errors.push(error.message));
        await page.goto(process.argv[2]);
        await page.waitForFunction(()=>document.querySelector('foliate-view')?.renderer?.getContents()[0]?.doc.querySelector('#valid-image')?.naturalWidth===20);
        await page.evaluate(()=>{
            window.bookDoc=document.querySelector('foliate-view').renderer.getContents()[0].doc;
            window.cspBlocks=[];
            bookDoc.addEventListener('securitypolicyviolation',event=>cspBlocks.push({directive:event.effectiveDirective,url:event.blockedURI}));
        });
        for(let round=0;round<3;round++){
            const sources=await page.evaluate(()=>{
                const ids=['valid-image','event-image','remote-image','picture-source','svg-image'];
                const snapshot=()=>ids.map(id=>{
                    const element=bookDoc.getElementById(id);
                    return [id,...['src','srcset','href','xlink:href'].map(name=>element.getAttribute(name))];
                });
                if(bookDoc.querySelector('script,[onload],[onerror],[src^="javascript:"]'))throw Error('Unsafe publisher content survived sanitization');
                if(window.publisherScriptRan)throw Error('Publisher script ran');
                const before=snapshot();
                publication.visibility(false);
                if(bookDoc.querySelector('img[src],source[srcset],image[href],image[*|href]'))throw Error('Suspension retained image URLs');
                if(bookDoc.defaultView.getComputedStyle(bookDoc.getElementById('inline-image')).backgroundImage!=='none')throw Error('Suspension retained CSS image');
                publication.visibility(true);
                return {before,after:snapshot()};
            });
            assert.deepEqual(sources.after,sources.before);
            await page.waitForFunction(()=>bookDoc.getElementById('valid-image').naturalWidth===20&&bookDoc.defaultView.getComputedStyle(bookDoc.getElementById('valid-image')).visibility==='visible');
            // Drain the restore's error/CSP events before the next generation.
            await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
        }
        const evidence=await page.evaluate(target=>{
            const blocked=cspBlocks.filter(event=>event.url.startsWith(target)&&event.directive==='img-src');
            if(window.publisherScriptRan)throw Error('Restoration executed publisher code');
            if(bookDoc.querySelector('script,[onload],[onerror],[src^="javascript:"]'))throw Error('Restoration revived sanitized publisher content');
            if(!bookDoc.getElementById('remote-image').getAttribute('src').startsWith(target))throw Error('Remote-image fixture did not survive into the restore path');
            if(bookDoc.getElementById('remote-image').naturalWidth!==0)throw Error('Cross-origin image bypassed CSP');
            if(blocked.length===0)throw Error('Restored hostile images did not exercise CSP');
            return {restores:3,cspBlocks:blocked.length};
        },process.argv[3]);
        assert.deepEqual(errors,[]);
        process.stdout.write(JSON.stringify(evidence));
    }finally{await browser.close();}
})().catch(error=>{process.stderr.write(error.stack);process.exitCode=1;});
