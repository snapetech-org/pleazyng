// SPDX-License-Identifier: GPL-3.0-or-later
// Member functions of the controller, using the same account/v1 routes as
// lib/services/supporter/lifetime_account_client.dart. Secrets stay in RAM.
    static string object(std::initializer_list<std::pair<const char*,string>> fields) {
        Json data(cJSON_CreateObject(),cJSON_Delete);
        for(const auto& field:fields)cJSON_AddStringToObject(data.get(),field.first,field.second.c_str());
        return asJson(data.get());
    }
    void confirmed(string title,string warning,Action accept){
        show(title,warning);
        add("Cancel","Keep current settings","",[this]{back();});
        add("Confirm",warning,"",[this,accept]{back();accept();});
    }
    void displayCode(const string& value,bool pair=false){
        string prefix=pair?store+".":"plr1-";
        if(value.find(prefix)!=0 || value.size()!=prefix.size()+(pair?32:64) ||
           value.find_first_not_of("0123456789abcdef",prefix.size())!=string::npos){
            page.hint="No valid code returned. Generate a new one.";return;
        }
        show(pair?"Claim a gift":"Save your recovery code",
             pair?"Pair on the Pleazyng gift claim page within 10 minutes.":"Keep this code private. Copy both lines without spaces.");
        sensitive=true;
        for(size_t i=0;i<value.size();i+=40)
            add(value.substr(i,40),"","",[]{});
        add("Done","Clear this screen","",[this]{back();});
    }
    void authentication(const string& action,const string& body){
        fetch(endpoint(action),body,action=="password"?"Authorization: Bearer "+session:"",
            [this,action](const string& raw){
                Json result(cJSON_ParseWithLength(raw.data(),raw.size()),cJSON_Delete);
                auto token=str(result.get(),"token");
                if(token.size()!=64 || token.find_first_not_of("0123456789abcdef")!=string::npos){
                    page.hint="Unexpected authentication response";return;
                }
                parentalLockNow();
                login=str(result.get(),"handle");session=token;lifetimeOwned=false;
                account(false);
                if(action=="login")refresh();
                else displayCode(str(result.get(),"recoveryCode"));
            });
    }
    void newPassword(std::function<void(string)> done){
        prompt("New password (14 to 256 bytes)",[this,done](string password){
            if(password.size()<14 || password.size()>256){page.hint="Password must be 14 to 256 bytes";return;}
            prompt("Confirm new password",[this,password,done](string repeat){
                if(password==repeat)done(password);
                else page.hint="Passwords did not match";
            },true);
        },true);
    }
    void beginAuth(const string& action,const string& platform){
        store=platform;
        prompt("Pleazyng handle",[this,action](string user){
            if(action=="login"){
                prompt("Pleazyng password",[this,user](string password){
                    if(password.size()<14 || password.size()>256){page.hint="Password must be 14 to 256 bytes";return;}
                    authentication("login",object({{"handle",user},{"password",password}}));
                },true);
            }else if(action=="register"){
                newPassword([this,user](string password){
                    authentication("register",object({{"handle",user},{"password",password}}));
                });
            }else{
                prompt("Recovery code including plr1-",[this,user](string code){
                    if(code.size()!=69 || code.find("plr1-") || code.find_first_not_of("0123456789abcdef",5)!=string::npos){
                        page.hint="Check your recovery code";return;
                    }
                    newPassword([this,user,code](string password){
                        authentication("recover",object({{"handle",user},{"password",password},{"recoveryCode",code}}));
                    });
                },true);
            }
        });
    }
    void manageAccount(const string& action,bool all=false){
        prompt("Current Pleazyng password",[this,action,all](string password){
            if(action=="password"){
                newPassword([this,password](string pass){
                    authentication("password",object({{"currentPassword",password},{"password",pass}}));
                });
                return;
            }
            Json data(cJSON_CreateObject(),cJSON_Delete);
            cJSON_AddStringToObject(data.get(),"password",password.c_str());
            if(action=="revoke-sessions")cJSON_AddItemToObject(data.get(),"all",cJSON_CreateBool(all));
            fetch(endpoint(action),asJson(data.get()),"Authorization: Bearer "+session,[this,action,all](const string& s){
                if(action=="recovery-code"){
                    Json result(cJSON_ParseWithLength(s.data(),s.size()),cJSON_Delete);
                    displayCode(str(result.get(),"recoveryCode"));
                }else{
                    if(all){parentalLockNow();clearAccount();account(false);}
                    page.hint=all?"All sessions revoked":"Other devices signed out";
                }
            });
        },true);
    }
    void account(bool remember=true){
        show("Pleazyng account",session.empty()?"Choose the original purchase store. Sign-in lasts until you quit.":login,remember);
        if(session.empty()){
            for(string platform:{"play","apple"}){
                add(platform=="play"?"Google Play":"Apple App Store","Sign in with your existing account","",
                    [this,platform]{beginAuth("login",platform);});
            }
            for(string action:{"register","recover"}){
                add(action=="register"?"Create account":"Recover account","Choose a store","",[this,action]{
                    show("Choose store","Use the store linked to your account");
                    for(string platform:{"play","apple"})
                        add(platform=="play"?"Google Play":"Apple App Store","","",
                            [this,platform,action]{back();beginAuth(action,platform);});
                });
            }
            return;
        }
        add("Check lifetime access","Refresh purchases and gifts","",[this]{refresh();});
        add("Pair a gift","Generate a temporary code","",[this]{
            fetch(endpoint("gift-pair"),"{}","Authorization: Bearer "+session,[this](const string& s){
                Json reply(cJSON_ParseWithLength(s.data(),s.size()),cJSON_Delete);
                displayCode(str(reply.get(),"pair"),true);
            });
        });
        add("Change password","Replace your recovery code and sign out other devices","",[this]{manageAccount("password");});
        add("Replace recovery code","Invalidate the old recovery code","",[this]{
            confirmed("Replace recovery code","Your old code will stop working.",[this]{manageAccount("recovery-code");});
        });
        for(bool all:{false,true}){
            string name=all?"Sign out everywhere":"Sign out other devices";
            add(name,all?"Includes this PS5":"Keep this session","",[this,all,name]{
                confirmed(name,"This removes access until the next sign-in.",[this,all]{manageAccount("revoke-sessions",all);});
            });
        }
        add("Sign out","Remove this session","",[this]{
            parentalLockNow();string token=std::move(session);clearAccount();account(false);
            fetch(endpoint("logout"),"{}","Authorization: Bearer "+token,[this](const string&){page.hint="Signed out";});
        });
        add("Delete account","Permanently remove your Pleazyng account","",[this]{
            confirmed("Delete account","All sessions and linked claims will be removed.",[this]{
                prompt("Enter your handle to permanently delete your account",[this](string verify){
                    if(verify!=login){page.hint="Handle did not match. No changes made.";return;}
                    fetch(endpoint("delete"),"{}","Authorization: Bearer "+session,[this](const string&){
                        parentalLockNow();clearAccount();account(false);page.hint="Account deleted";
                    });
                });
            });
        });
    }
