const XLINK = 'http://www.w3.org/1999/xlink';
const IMAGE_CSS = ['background-image','border-image-source','mask-image','-webkit-mask-image'];
const GEOMETRY = ['width','height','min-width','min-height','max-width','max-height','visibility'];

// Keep the live DOM, ranges, overlays and reader state. Only URL strings and
// original inline declarations are retained while their decoded images are
// unowned. Weak keys avoid retaining chapters that Foliate replaces while hidden.
export class ImageResidency {
    #roots = new WeakMap();

    setVisible(root, visible) {
        if(!root)return;
        let state=this.#roots.get(root);
        if(visible){
            if(state && !state.visible)this.#restore(state);
            return;
        }
        if(!state){
            state={visible:true,version:0,entries:new Map(),sheet:null};
            this.#roots.set(root,state);
        }
        if(state.visible){state.visible=false;state.version++;}
        const doc=root.nodeType===9?root:root.ownerDocument;
        // Remove picture candidates before img.src so they cannot replace it.
        for(const element of root.querySelectorAll('picture source[srcset],img,image,feImage')){
            let entry=state.entries.get(element);
            if(!entry){
                entry={element,attributes:new Map(),styles:new Map(),cancel:null};
                const names=element.localName==='source'?['srcset']:
                    element.localName==='img'?['src','srcset']:['href','xlink:href'];
                for(const name of names)if(element.hasAttribute(name))entry.attributes.set(name,element.getAttribute(name));
                entry.image=element.localName==='img' && (entry.attributes.size>0 ||
                    element.parentElement?.localName==='picture' &&
                    [...element.parentElement.querySelectorAll('source')].some(source=>state.entries.has(source)));
                if(!entry.attributes.size && !entry.image)continue;
                state.entries.set(element,entry);
                if(element.localName==='img'){
                    const style=doc.defaultView.getComputedStyle(element);
                    const width=style.width,height=style.height;
                    for(const name of GEOMETRY)this.#saveStyle(entry,name);
                    // Preserve the box while the intrinsic dimensions disappear.
                    for(const [axis,value] of [['width',width],['height',height]]){
                        if(parseFloat(value)>0)for(const name of [axis,`min-${axis}`,`max-${axis}`])
                            element.style.setProperty(name,value,'important');
                    }
                    element.style.setProperty('visibility','hidden','important');
                }
            }
            entry.cancel?.();entry.cancel=null;
            for(const name of entry.attributes.keys())this.#removeAttribute(element,name);
        }
        // CSS backgrounds/masks can retain bitmaps even after every img is empty.
        // Inline !important declarations take precedence over a stylesheet, so
        // suspend those declarations explicitly and restore their exact priority.
        if(root.nodeType===9){
            for(const element of root.querySelectorAll('[style]')){
                const properties=IMAGE_CSS.filter(name=>element.style.getPropertyValue(name));
                if(!properties.length)continue;
                let entry=state.entries.get(element);
                if(!entry){entry={element,attributes:new Map(),styles:new Map(),cancel:null};state.entries.set(element,entry);}
                for(const name of properties){this.#saveStyle(entry,name);element.style.setProperty(name,'none','important');}
            }
            if(!state.sheet){
                const ns=doc.documentElement.namespaceURI==='http://www.w3.org/2000/svg'
                    ? 'http://www.w3.org/2000/svg':'http://www.w3.org/1999/xhtml';
                state.sheet=doc.createElementNS(ns,'style');
                state.sheet.textContent=`:root,:root *,:root *::before,:root *::after{${IMAGE_CSS.map(name=>`${name}:none!important`).join(';')}}`;
                (doc.head??doc.documentElement).append(state.sheet);
            }
        }
    }

    #saveStyle(entry, name) {
        if(!entry.styles.has(name))entry.styles.set(name,[entry.element.style.getPropertyValue(name),entry.element.style.getPropertyPriority(name)]);
    }

    #removeAttribute(element, name) {
        if(name==='xlink:href')element.removeAttributeNS(XLINK,'href');
        else element.removeAttribute(name);
    }

    #restoreStyle(entry) {
        for(const [name,[value,priority]] of entry.styles){
            if(value)entry.element.style.setProperty(name,value,priority);
            else entry.element.style.removeProperty(name);
        }
    }

    #restore(state) {
        state.visible=true;
        const version=++state.version;
        state.sheet?.remove();state.sheet=null;
        // Install listeners before picture sources can initiate an image load.
        for(const entry of state.entries.values()){
            const {element}=entry;
            const finish=()=>{
                cancel();
                if(!state.visible || state.version!==version)return;
                if(entry.cancel===cancel)entry.cancel=null;
                this.#restoreStyle(entry);state.entries.delete(element);
            };
            const cancel=()=>{element.removeEventListener('load',finish);element.removeEventListener('error',finish);};
            if(entry.image){
                element.addEventListener('load',finish,{once:true});
                element.addEventListener('error',finish,{once:true});
                entry.cancel=cancel;
                entry.finish=finish;
            }
        }
        for(const entry of [...state.entries.values()]){
            for(const [name,value] of entry.attributes){
                if(name==='xlink:href')entry.element.setAttributeNS(XLINK,name,value);
                else entry.element.setAttribute(name,value);
            }
            if(entry.image){
                // Cached data URLs may already be complete. Do not wait forever
                // for an event that fired before this visibility transition.
                if(entry.element.complete && entry.element.naturalWidth)queueMicrotask(entry.finish);
            }else{this.#restoreStyle(entry);state.entries.delete(entry.element);}
        }
    }

    release(root) {
        this.setVisible(root,false);
        const state=this.#roots.get(root);
        if(!state)return;
        state.version++;
        for(const entry of state.entries.values())entry.cancel?.();
        state.entries.clear();state.sheet?.remove();
        this.#roots.delete(root);
    }
}
