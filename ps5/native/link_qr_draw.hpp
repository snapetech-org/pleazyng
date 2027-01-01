// SPDX-License-Identifier: GPL-3.0-or-later
// Authentication codes and external service links share the same native
// module grid. A four-module white border stays outside the payload.
static void drawLinkQr(DrawList& list,const ui::Fonts& f,const plztv::LinkView& v,Color muted){
    const auto white=Color::rgb(0xffffff);
    const int scale=std::max(1,452/(v.qr->size+8));
    const float width=float(scale*(v.qr->size+8)),x=960-width/2,y=370;
    list.rounded_rect({x,y,width,width},0,white);
    for(auto run:v.qr->runs)
        list.rounded_rect({x+(4+run.x)*scale,y+(4+run.y)*scale,float(run.length*scale),float(scale)},0,Color::rgb(0));
    if(v.external){
        ui::text(list,f.semibold,fit(f.semibold,v.code,38,1420),960,910,38,white,Align::center);
        ui::text(list,f.regular,"Circle   Back",960,991,28,muted,Align::center);
        return;
    }
    ui::text(list,f.semibold,v.code,960,910,56,white,Align::center);
    auto time=std::to_string(v.seconds/60)+":"+(v.seconds%60<10?"0":"")+std::to_string(v.seconds%60);
    ui::text(list,f.regular,"Time remaining   "+time+"      Circle   Cancel",960,991,28,muted,Align::center);
}
