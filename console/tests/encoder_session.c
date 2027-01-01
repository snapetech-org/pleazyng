// SPDX-License-Identifier: GPL-3.0-or-later
#include "../../ps5/native/encoder_session.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    char id[128], path[768];
    assert(plz_query_value("x?key=a&playsessionID=a%2Bb%26x%3D1%25#ignored","PlaySessionId",id,sizeof id)==1);
    assert(!strcmp(id,"a+b&x=1%"));
    assert(plz_stop_encoding(path,sizeof path,"device/1",id));
    assert(!strcmp(path,"/Videos/ActiveEncodings?deviceId=device%2F1&playSessionId=a%2Bb%26x%3D1%25"));
    assert(!plz_stop_encoding(path,8,"d",id) && !path[0]);
    assert(!plz_stop_encoding(path,sizeof path,"d","") && !path[0]);
    assert(!plz_stop_encoding(path,sizeof path,"","s") && !path[0]);
    assert(!plz_query_value("x#?id=foo","id",id,sizeof id));
    const char *bad[]={"?ID=a&id=b","?id","?id=","?id=%","?id=%0","?id=%xz","?id=%00","?id=abc%0a"};
    for(size_t i=0;i<sizeof bad/sizeof bad[0];++i)
        assert(plz_query_value(bad[i],"id",id,sizeof id)==-1 && !*id);
    assert(plz_query_value("?id=abc","id",id,3)==-1 && !*id);
    assert(plz_query_value("?id=abc","id",id,4)==1 && !strcmp(id,"abc"));
    puts("Console conversion identity and scoped release paths passed");
}
