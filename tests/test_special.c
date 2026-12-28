#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <stdint.h>
#include <sys/stat.h>
#include "../include/if_special.h"
static int fails=0, checks=0;
#define CHECK(cond,msg) do{checks++; if(!(cond)){fails++; printf("FAIL %s:%d %s\n",__FILE__,__LINE__,msg);}}while(0)
static const char* bufstr(IllcaSpecialBuf*b){ if(!b->data) return ""; if(b->len<b->cap) b->data[b->len]=0; return (const char*)b->data; }
static void bufinit(IllcaSpecialBuf*b){ b->data=NULL; b->len=0; b->cap=0; }
static void buffree(IllcaSpecialBuf*b){ free(b->data); bufinit(b); }
static void write_file(const char*path,const char*text){ FILE*f=fopen(path,"wb"); if(f){fwrite(text,1,strlen(text),f); fclose(f);} }

static const char* SAMPLE_PDF =
"%PDF-1.7\n"
"1 0 obj\n<< /Type /Catalog /Pages 2 0 R /Outlines 8 0 R /AcroForm << /Fields [7 0 R] >> >>\nendobj\n"
"2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n"
"3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R /Annots [6 0 R 7 0 R] >>\nendobj\n"
"4 0 obj\n<< /Length 220 >>\nstream\n"
"1 0 0 rg 100 600 200 80 re f\n"
"0 0 1 rg 100 500 200 40 re f\n"
"BT /F1 24 Tf 0 0 0 rg 100 700 Td (Hello Illca PDF) Tj ET\n"
"BT /F1 14 Tf 100 660 Td (Second line of text) Tj ET\n"
"endstream\nendobj\n"
"5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>\nendobj\n"
"6 0 obj\n<< /Type /Annot /Subtype /Link /Rect [100 600 300 680] /A << /S /URI /URI (https://example.com/) >> >>\nendobj\n"
"7 0 obj\n<< /Type /Annot /Subtype /Widget /FT /Tx /T (username) /V (initial) /Rect [100 400 300 430] /DA (/Helv 12 Tf 0 g) >>\nendobj\n"
"8 0 obj\n<< /Type /Outlines /First 9 0 R /Last 9 0 R /Count 1 >>\nendobj\n"
"9 0 obj\n<< /Title (Chapter One) /Parent 8 0 R /Dest [3 0 R /XYZ 0 792 0] >>\nendobj\n"
"10 0 obj\n<< /Title (Sample Document) /Author (Illca Test) >>\nendobj\n"
"trailer\n<< /Root 1 0 R /Info 10 0 R >>\n%%EOF\n";

int main(int argc,char**argv){
    const char* ftp_url=NULL; int do_tor=0; const char* onion_url=NULL;
    for(int i=1;i<argc;i++){
        if(strncmp(argv[i],"ftp://",6)==0||strncmp(argv[i],"ftps://",7)==0) ftp_url=argv[i];
        else if(strcmp(argv[i],"--tor")==0) do_tor=1;
        else if(strstr(argv[i],".onion")) onion_url=argv[i];
    }
    CHECK(if_scheme_classify("https://example.com/")==2,"classify https");
    CHECK(if_scheme_classify("file:///tmp/x")==3,"classify file");
    CHECK(if_scheme_classify("data:text/plain,hi")==4,"classify data");
    CHECK(if_scheme_classify("blob:https://example.com/abc")==5,"classify blob");
    CHECK(if_scheme_classify("view-source:https://example.com/")==7,"classify view-source");
    CHECK(if_scheme_classify("ftp://ftp.example.com/")==8,"classify ftp");
    CHECK(!if_scheme_is_navigable("javascript:alert(1)"),"javascript not navigable");

    IllcaSpecialBuf mime,body; bufinit(&mime); bufinit(&body);
    CHECK(if_data_url_parse("data:text/plain;base64,SGVsbG8sIFdvcmxkIQ==",&mime,&body)==0,"data b64 parse");
    CHECK(strcmp(bufstr(&mime),"text/plain")==0&&strcmp(bufstr(&body),"Hello, World!")==0,"data b64 content");
    buffree(&mime); buffree(&body);
    CHECK(if_data_url_parse("data:,Hello%20There",&mime,&body)==0&&strcmp(bufstr(&body),"Hello There")==0,"data percent");
    buffree(&mime); buffree(&body);
    IllcaSpecialBuf enc; bufinit(&enc);
    CHECK(if_data_url_encode("text/plain",(unsigned char*)"abc",3,&enc)==0&&strcmp(bufstr(&enc),"data:text/plain;base64,YWJj")==0,"data encode");
    buffree(&enc);

    IllcaSpecialBuf blob_url; bufinit(&blob_url);
    CHECK(if_blob_create("https://example.com","text/plain",(unsigned char*)"blob-data",9,&blob_url)==0,"blob create");
    char blob_copy[256]; snprintf(blob_copy,sizeof(blob_copy),"%s",bufstr(&blob_url));
    buffree(&mime); buffree(&body);
    CHECK(if_blob_resolve(blob_copy,&mime,&body)==0&&strcmp(bufstr(&body),"blob-data")==0,"blob resolve");
    CHECK(if_blob_revoke(blob_copy)==0&&if_blob_resolve(blob_copy,&mime,&body)!=0,"blob revoke");
    buffree(&blob_url); buffree(&mime); buffree(&body);

    mkdir("/tmp/illca-special-test",0755);
    write_file("/tmp/illca-special-test/hello.txt","file-body");
    CHECK(if_file_url_read("file:///tmp/illca-special-test/hello.txt",&mime,&body)==0&&strcmp(bufstr(&body),"file-body")==0,"file read");
    buffree(&mime); buffree(&body);
    CHECK(if_file_url_read("file:///tmp/illca-special-test/",&mime,&body)==0&&strstr(bufstr(&body),"hello.txt")!=NULL,"file dir listing");
    buffree(&mime); buffree(&body);

    IllcaSpecialBuf about; bufinit(&about);
    CHECK(if_about_page("about:version",&about)==0&&strstr(bufstr(&about),"Illca")!=NULL,"about version");
    buffree(&about);
    CHECK(if_about_page("about:blank",&about)==0,"about blank");
    buffree(&about);
    IllcaSpecialBuf vs; bufinit(&vs);
    CHECK(if_view_source_wrap("https://example.com/",(unsigned char*)"<b>x</b>",8,&vs)==0&&strstr(bufstr(&vs),"&lt;b&gt;")!=NULL,"view-source escape");
    buffree(&vs);

    int dl_id=0; char err[256]={0};
    CHECK(if_download_add("data:text/plain,downloaded-body","/tmp/illca-special-test","../evil/name.txt",&dl_id)==0&&dl_id>0,"download add sanitize");
    CHECK(if_download_run(dl_id,err,sizeof(err))==0,"download run data");
    IllcaSpecialBuf dl_json; bufinit(&dl_json);
    CHECK(if_download_info(dl_id,&dl_json)==0&&strstr(bufstr(&dl_json),"complete")!=NULL,"download info complete");
    printf("download: %s\n",bufstr(&dl_json));
    buffree(&dl_json);
    CHECK(if_download_count()>=1,"download count");

    const char* article="<html><head><title>My Article</title></head><body><nav>menu links</nav><article><h1>My Article</h1><p>First paragraph with enough text to be readable content here.</p><p>Second paragraph follows with more detail and explanation.</p><p>Third paragraph concludes the article nicely.</p></article><footer>copyright</footer></body></html>";
    IllcaSpecialBuf reader,title; bufinit(&reader); bufinit(&title);
    CHECK(if_reader_extract((unsigned char*)article,strlen(article),"https://example.com/a",&reader,&title)==0,"reader extract");
    CHECK(strcmp(bufstr(&title),"My Article")==0&&strstr(bufstr(&reader),"First paragraph")!=NULL&&strstr(bufstr(&reader),"menu links")==NULL,"reader content");
    buffree(&reader); buffree(&title);

    IllcaSpecialBuf printed; bufinit(&printed);
    CHECK(if_print_text_to_pdf("Printed Title",(unsigned char*)"Line one\nLine two\nLine three",28,&printed)==0&&printed.len>200&&memcmp(printed.data,"%PDF-",5)==0,"print to pdf");
    IllcaPdf* printed_doc=NULL;
    CHECK(if_pdf_open(printed.data,printed.len,NULL,&printed_doc,err,sizeof(err))==0&&printed_doc!=NULL,"printed pdf reopen");
    if(printed_doc){
        CHECK(if_pdf_page_count(printed_doc)==1,"printed pdf pages");
        IllcaSpecialBuf ptext; bufinit(&ptext);
        CHECK(if_pdf_page_text(printed_doc,0,&ptext)==0&&strstr(bufstr(&ptext),"Line one")!=NULL,"printed pdf text");
        buffree(&ptext);
        if_pdf_close(printed_doc);
    }
    buffree(&printed);

    IllcaPdf* doc=NULL;
    int rc=if_pdf_open((unsigned char*)SAMPLE_PDF,strlen(SAMPLE_PDF),NULL,&doc,err,sizeof(err));
    CHECK(rc==0&&doc!=NULL,"sample pdf open");
    if(doc){
        CHECK(if_pdf_page_count(doc)==1,"sample pdf page count");
        double w=0,h=0; int rot=-1;
        CHECK(if_pdf_page_size(doc,0,&w,&h,&rot)==0&&w==612&&h==792,"sample pdf page size");
        IllcaSpecialBuf text; bufinit(&text);
        CHECK(if_pdf_page_text(doc,0,&text)==0&&strstr(bufstr(&text),"Hello Illca PDF")!=NULL&&strstr(bufstr(&text),"Second line")!=NULL,"sample pdf text");
        printf("pdf text: %s\n",bufstr(&text));
        buffree(&text);
        IllcaSpecialBuf items; bufinit(&items);
        CHECK(if_pdf_page_text_items_json(doc,0,&items)==0&&strstr(bufstr(&items),"Hello Illca PDF")!=NULL,"pdf text items");
        buffree(&items);
        IllcaSpecialBuf info; bufinit(&info);
        CHECK(if_pdf_info_json(doc,&info)==0&&strstr(bufstr(&info),"Sample Document")!=NULL,"pdf info");
        printf("pdf info: %s\n",bufstr(&info));
        buffree(&info);
        IllcaSpecialBuf outline; bufinit(&outline);
        CHECK(if_pdf_outline_json(doc,&outline)==0&&strstr(bufstr(&outline),"Chapter One")!=NULL,"pdf outline");
        buffree(&outline);
        IllcaSpecialBuf links; bufinit(&links);
        CHECK(if_pdf_links_json(doc,0,&links)==0&&strstr(bufstr(&links),"https://example.com/")!=NULL,"pdf links");
        printf("pdf links: %s\n",bufstr(&links));
        buffree(&links);
        IllcaSpecialBuf fields; bufinit(&fields);
        CHECK(if_pdf_form_fields_json(doc,&fields)==0&&strstr(bufstr(&fields),"username")!=NULL&&strstr(bufstr(&fields),"initial")!=NULL,"pdf form fields");
        printf("pdf fields: %s\n",bufstr(&fields));
        buffree(&fields);
        IllcaSpecialBuf filled; bufinit(&filled);
        CHECK(if_pdf_set_field(doc,"username","alice",&filled)==0&&filled.len>strlen(SAMPLE_PDF),"pdf set field");
        IllcaPdf* filled_doc=NULL;
        CHECK(if_pdf_open(filled.data,filled.len,NULL,&filled_doc,err,sizeof(err))==0&&filled_doc!=NULL,"filled pdf reopen");
        if(filled_doc){
            IllcaSpecialBuf f2; bufinit(&f2);
            CHECK(if_pdf_form_fields_json(filled_doc,&f2)==0&&strstr(bufstr(&f2),"alice")!=NULL,"filled pdf value");
            buffree(&f2);
            if_pdf_close(filled_doc);
        }
        buffree(&filled);
        unsigned char* rgba=NULL; int rw=0,rh=0;
        CHECK(if_pdf_render_page(doc,0,1.0,&rgba,&rw,&rh)==0&&rgba!=NULL&&rw==612&&rh==792,"pdf render rgba");
        if(rgba){
            long nonwhite=0; for(long i=0;i<(long)rw*rh;i++){ if(rgba[i*4]<250||rgba[i*4+1]<250||rgba[i*4+2]<250) nonwhite++; }
            printf("pdf render nonwhite pixels: %ld\n",nonwhite);
            CHECK(nonwhite>10000,"pdf render painted rects/text");
            free(rgba);
        }
        IllcaSpecialBuf png; bufinit(&png);
        CHECK(if_pdf_render_page_png(doc,0,1.0,&png)==0&&png.len>1000&&png.data[0]==0x89&&png.data[1]=='P',"pdf render png");
        FILE*pf=fopen("/tmp/illca-special-test/sample.png","wb"); if(pf){fwrite(png.data,1,png.len,pf); fclose(pf);}
        printf("pdf png bytes: %zu saved /tmp/illca-special-test/sample.png\n",png.len);
        buffree(&png);
        if_pdf_close(doc);
    }

    IllcaSpecialBuf listing; bufinit(&listing);
    const char* unix_list="-rw-r--r-- 1 user group 1234 Jan  1  2026 hello.txt\ndrwxr-xr-x 2 user group 4096 Feb  2  2026 subdir\n";
    CHECK(if_ftp_parse_listing((unsigned char*)unix_list,strlen(unix_list),&listing)==0&&strstr(bufstr(&listing),"hello.txt")!=NULL&&strstr(bufstr(&listing),"subdir")!=NULL,"ftp unix listing parse");
    buffree(&listing);
    const char* mlsd="type=file;size=42;modify=20260101000000; data.bin\r\ntype=dir;modify=20260101000000; folder\r\n";
    CHECK(if_ftp_parse_listing((unsigned char*)mlsd,strlen(mlsd),&listing)==0&&strstr(bufstr(&listing),"data.bin")!=NULL,"ftp mlsd parse");
    buffree(&listing);
    IllcaSpecialBuf ftp_json; bufinit(&ftp_json);
    CHECK(if_ftp_parse_url("ftp://user:pass@ftp.example.com:2121/path/file.txt",&ftp_json)==0&&strstr(bufstr(&ftp_json),"ftp.example.com")!=NULL,"ftp url parse");
    buffree(&ftp_json);

    mkdir("/tmp/illca-special-test/ext",0755);
    mkdir("/tmp/illca-special-test/ext/_locales",0755);
    mkdir("/tmp/illca-special-test/ext/_locales/ja",0755);
    mkdir("/tmp/illca-special-test/ext/_locales/en",0755);
    write_file("/tmp/illca-special-test/ext/manifest.json","{\"manifest_version\":3,\"name\":\"__MSG_appName__\",\"version\":\"1.2.3\",\"default_locale\":\"en\",\"content_scripts\":[{\"matches\":[\"https://example.com/*\"],\"js\":[\"content.js\"],\"run_at\":\"document_end\"}],\"web_accessible_resources\":[{\"resources\":[\"images/*.png\"],\"matches\":[\"https://example.com/*\"]}]}");
    write_file("/tmp/illca-special-test/ext/_locales/ja/messages.json","{\"appName\":{\"message\":\"テスト拡張\"},\"greeting\":{\"message\":\"こんにちは $USER$ さん ($1)\",\"placeholders\":{\"user\":{\"content\":\"$1\"}}}}");
    write_file("/tmp/illca-special-test/ext/_locales/en/messages.json","{\"appName\":{\"message\":\"Test Extension\"}}");
    IllcaExtLocales* locales=if_ext_locales_open("/tmp/illca-special-test/ext","ja_JP","en");
    CHECK(locales!=NULL,"locales open ja fallback");
    if(locales){
        CHECK(strcmp(if_ext_locales_locale(locales),"ja")==0,"locales ja selected");
        IllcaSpecialBuf msg; bufinit(&msg);
        CHECK(if_ext_locales_get_message(locales,"appName",NULL,&msg)==0&&strstr(bufstr(&msg),"テスト")!=NULL,"locales appName");
        buffree(&msg);
        CHECK(if_ext_locales_get_message(locales,"greeting","[\"Alice\"]",&msg)==0&&strstr(bufstr(&msg),"Alice")!=NULL,"locales placeholder");
        printf("locale greeting: %s\n",bufstr(&msg));
        buffree(&msg);
        const char* manifest="{\"name\":\"__MSG_appName__\"}";
        IllcaSpecialBuf resolved; bufinit(&resolved);
        CHECK(if_ext_locales_resolve_manifest(locales,(unsigned char*)manifest,strlen(manifest),&resolved)==0&&strstr(bufstr(&resolved),"テスト")!=NULL,"locales manifest resolve");
        buffree(&resolved);
        if_ext_locales_close(locales);
    }
    unsigned char frame[4*2*4];
    for(int i=0;i<8;i++){frame[i*4]=255;frame[i*4+1]=0;frame[i*4+2]=0;frame[i*4+3]=255;}
    CHECK(if_ext_capture_register_frame(7,"https://example.com/",frame,4,2)==0,"capture register");
    IllcaSpecialBuf capture; bufinit(&capture);
    CHECK(if_ext_capture_visible_tab(7,"png",0,&capture)==0&&strncmp(bufstr(&capture),"data:image/png;base64,",22)==0&&capture.len>50,"capture visible tab png data url");
    printf("capture data url len: %zu\n",capture.len);
    buffree(&capture);
    CHECK(if_ext_capture_visible_tab(7,"jpeg",90,&capture)==0&&strncmp(bufstr(&capture),"data:image/jpeg;base64,",23)==0&&capture.len>100,"capture visible tab jpeg data url");
    printf("capture jpeg data url len: %zu\n",capture.len);
    buffree(&capture);
    CHECK(if_ext_capture_visible_tab(999,"png",0,&capture)!=0,"capture unknown tab fails");
    buffree(&capture);
    IllcaSpecialBuf store_url; bufinit(&store_url);
    CHECK(if_ext_store_download_url("https://chromewebstore.google.com/detail/example/abcdefghijklmnopqrstuvwxyz123456",&store_url)==0&&strstr(bufstr(&store_url),"clients2.google.com")!=NULL,"store chrome download url");
    buffree(&store_url);
    CHECK(if_ext_store_download_url("https://addons.mozilla.org/en-US/firefox/addon/ublock-origin/",&store_url)==0&&strstr(bufstr(&store_url),"ublock-origin")!=NULL&&strstr(bufstr(&store_url),".xpi")!=NULL,"store amo download url");
    buffree(&store_url);
    CHECK(if_ext_version_compare("1.2.3","1.10.0")<0&&if_ext_version_compare("2.0","2.0.0")==0,"version compare");
    IllcaSpecialBuf plan; bufinit(&plan);
    CHECK(if_ext_content_script_plan("/tmp/illca-special-test/ext","https://example.com/page",&plan)==0&&strstr(bufstr(&plan),"content.js")!=NULL,"content script plan match");
    buffree(&plan);
    CHECK(if_ext_content_script_plan("/tmp/illca-special-test/ext","https://other.example/page",&plan)==0&&strcmp(bufstr(&plan),"[]")==0,"content script plan no match");
    buffree(&plan);
    CHECK(if_ext_web_accessible("/tmp/illca-special-test/ext","images/logo.png","https://example.com/"),"web accessible match");
    CHECK(!if_ext_web_accessible("/tmp/illca-special-test/ext","secret.txt","https://example.com/"),"web accessible deny");

    unsigned char digest[32];
    CHECK(if_tor_sha3_256((unsigned char*)"",0,digest)==0&&digest[0]==0xa7&&digest[1]==0xff&&digest[2]==0xc6,"sha3 empty vector");
    CHECK(if_tor_sha3_256((unsigned char*)"abc",3,digest)==0&&digest[0]==0x3a&&digest[1]==0x98&&digest[2]==0x5d,"sha3 abc vector");
    unsigned char onion_pub[32];
    CHECK(if_tor_onion_address_parse("duckduckgogg42xjoc72x3sjasowoarfbgcmvfimaftt6twagswzczad.onion",onion_pub)==0,"onion address parse valid");
    CHECK(if_tor_onion_address_parse("duckduckgogg42xjoc72x3sjasowoarfbgcmvfimaftt6twagswzczae.onion",onion_pub)!=0,"onion address checksum reject");
    {
        unsigned char pk[32]={0xd7,0x5a,0x98,0x01,0x82,0xb1,0x0a,0xb7,0xd5,0x4b,0xfe,0xd3,0xc9,0x64,0x07,0x3a,0x0e,0xe1,0x72,0xf3,0xda,0xa6,0x23,0x25,0xaf,0x02,0x1a,0x68,0xf7,0x07,0x51,0x1a};
        unsigned char sig[64]={0xe5,0x56,0x43,0x00,0xc3,0x60,0xac,0x72,0x90,0x86,0xe2,0xcc,0x80,0x6e,0x82,0x8a,0x84,0x87,0x7f,0x1e,0xb8,0xe5,0xd9,0x74,0xd8,0x73,0xe0,0x65,0x22,0x49,0x01,0x55,0x5f,0xb8,0x82,0x15,0x90,0xa3,0x3b,0xac,0xc6,0x1e,0x39,0x70,0x1c,0xf9,0xb4,0x6b,0xd2,0x5b,0xf5,0xf0,0x59,0x5b,0xbe,0x24,0x65,0x51,0x41,0x43,0x8e,0x7a,0x10,0x0b};
        CHECK(if_tor_ed25519_verify(pk,(unsigned char*)"",0,sig),"ed25519 rfc8032 vector");
        sig[0]^=1;
        CHECK(!if_tor_ed25519_verify(pk,(unsigned char*)"",0,sig),"ed25519 reject bad sig");
    }

    {
        const char* enc_path=getenv("IF_TEST_PDF_ENC");
        const char* flate_path=getenv("IF_TEST_PDF_FLATE");
        const char* xpi_path=getenv("IF_TEST_XPI");
        const char* xar_path=getenv("IF_TEST_XAR");
        const char* anchor_path=getenv("IF_TEST_ANCHOR_PEM");
        if(enc_path){
            IllcaPdf* enc_doc=NULL;
            int erc=if_pdf_open_file(enc_path,"wrong", &enc_doc,err,sizeof(err));
            printf("encrypted pdf wrong password rc=%d err=%s\n",erc,err);
            CHECK(erc!=0,"encrypted pdf wrong password rejected");
            if(enc_doc) if_pdf_close(enc_doc);
            enc_doc=NULL;
            erc=if_pdf_open_file(enc_path,"secret",&enc_doc,err,sizeof(err));
            printf("encrypted pdf rc=%d err=%s\n",erc,err);
            CHECK(erc==0&&enc_doc!=NULL&&if_pdf_is_encrypted(enc_doc)&&if_pdf_is_unlocked(enc_doc),"encrypted pdf unlock");
            if(enc_doc){
                IllcaSpecialBuf etext; bufinit(&etext);
                CHECK(if_pdf_page_text(enc_doc,0,&etext)==0&&strstr(bufstr(&etext),"Encrypted Hello")!=NULL,"encrypted pdf text");
                buffree(&etext);
                if_pdf_close(enc_doc);
            }
        }
        if(flate_path){
            IllcaPdf* fdoc=NULL;
            int frc2=if_pdf_open_file(flate_path,NULL,&fdoc,err,sizeof(err));
            CHECK(frc2==0&&fdoc!=NULL,"flate image pdf open");
            if(fdoc){
                IllcaSpecialBuf ftext; bufinit(&ftext);
                CHECK(if_pdf_page_text(fdoc,0,&ftext)==0&&strstr(bufstr(&ftext),"Flate And Image")!=NULL,"flate pdf text");
                buffree(&ftext);
                unsigned char* frgba=NULL; int fw=0,fh=0;
                CHECK(if_pdf_render_page(fdoc,0,1.0,&frgba,&fw,&fh)==0&&frgba!=NULL,"flate image pdf render");
                if(frgba){
                    long red=0,green=0,blue=0;
                    for(long i=0;i<(long)fw*fh;i++){ if(frgba[i*4]>200&&frgba[i*4+1]<80&&frgba[i*4+2]<80)red++; if(frgba[i*4]<80&&frgba[i*4+1]>200&&frgba[i*4+2]<80)green++; if(frgba[i*4]<80&&frgba[i*4+1]<80&&frgba[i*4+2]>200)blue++; }
                    printf("flate image pixels red=%ld green=%ld blue=%ld\n",red,green,blue);
                    CHECK(red>1000&&green>1000&&blue>1000,"image xobject painted");
                    free(frgba);
                }
                if_pdf_close(fdoc);
            }
        }
        const char* inline_path=getenv("IF_TEST_PDF_INLINE");
        if(inline_path){
            IllcaPdf* idoc=NULL;
            int irc=if_pdf_open_file(inline_path,NULL,&idoc,err,sizeof(err));
            CHECK(irc==0&&idoc!=NULL,"inline shading pdf open");
            if(idoc){
                unsigned char* irgba=NULL; int iw=0,ih=0;
                CHECK(if_pdf_render_page(idoc,0,1.0,&irgba,&iw,&ih)==0&&irgba!=NULL,"inline shading render");
                if(irgba){
                    long red=0,blue=0,green=0;
                    for(long i=0;i<(long)iw*ih;i++){ if(irgba[i*4]>180&&irgba[i*4+1]<90&&irgba[i*4+2]<90)red++; if(irgba[i*4]<90&&irgba[i*4+1]<90&&irgba[i*4+2]>180)blue++; if(irgba[i*4]<90&&irgba[i*4+1]>180&&irgba[i*4+2]<90)green++; }
                    printf("inline/shading pixels red=%ld green=%ld blue=%ld\n",red,green,blue);
                    CHECK(red>1000&&blue>1000&&green>1000,"shading gradient and inline image painted");
                    free(irgba);
                }
                if_pdf_close(idoc);
            }
        }
        const char* store_test_url=getenv("IF_TEST_STORE_URL");
        if(store_test_url){
            IllcaSpecialBuf install_json; bufinit(&install_json);
            int src=if_ext_store_install(store_test_url,"/tmp/illca-special-test/ext-installed",false,&install_json,err,sizeof(err));
            printf("store install rc=%d err=%s json=%s\n",src,err,bufstr(&install_json));
            CHECK(src==0,"store install from local server");
            buffree(&install_json);
        }
        if(xpi_path){
            IllcaSpecialBuf certs; bufinit(&certs); size_t cert_count=0;
            int crc=if_ext_package_certs_der(xpi_path,&certs,&cert_count);
            printf("xpi certs rc=%d count=%zu bytes=%zu\n",crc,cert_count,certs.len);
            CHECK(crc==0&&cert_count>=1&&certs.len>100,"xpi cert extraction");
            buffree(&certs);
            if(anchor_path){
                FILE* af=fopen(anchor_path,"rb"); char anchor_buf[8192]; size_t anchor_len=af?fread(anchor_buf,1,sizeof(anchor_buf),af):0; if(af)fclose(af);
                int vrc=if_ext_package_verify_trust_anchor(xpi_path,(unsigned char*)anchor_buf,anchor_len,0,err,sizeof(err));
                printf("xpi trust anchor rc=%d err=%s\n",vrc,err);
                CHECK(vrc==0,"xpi trust anchor verify");
            }
        }
        if(xar_path){
            IllcaSpecialBuf certs; bufinit(&certs); size_t cert_count=0;
            int crc=if_ext_package_certs_der(xar_path,&certs,&cert_count);
            printf("xar certs rc=%d count=%zu bytes=%zu\n",crc,cert_count,certs.len);
            CHECK(crc==0&&cert_count>=1&&certs.len>100,"xar cert extraction");
            buffree(&certs);
        }
    }
    if(ftp_url){
        char urlbuf[1024];
        IllcaSpecialBuf flist; bufinit(&flist);
        snprintf(urlbuf,sizeof(urlbuf),"%s/",ftp_url);
        int frc=if_ftp_list(urlbuf,&flist,err,sizeof(err));
        printf("ftp list rc=%d err=%s json=%s\n",frc,err,bufstr(&flist));
        CHECK(frc==0&&strstr(bufstr(&flist),"hello.txt")!=NULL,"ftp live list");
        buffree(&flist);
        IllcaSpecialBuf fmime,fbody; bufinit(&fmime); bufinit(&fbody);
        snprintf(urlbuf,sizeof(urlbuf),"%s/hello.txt",ftp_url);
        frc=if_ftp_fetch(urlbuf,&fmime,&fbody,err,sizeof(err));
        printf("ftp fetch rc=%d err=%s body=%s\n",frc,err,bufstr(&fbody));
        CHECK(frc==0&&strstr(bufstr(&fbody),"ftp-hello-body")!=NULL,"ftp live fetch");
        buffree(&fmime); buffree(&fbody);
        snprintf(urlbuf,sizeof(urlbuf),"%s/uploaded.txt",ftp_url);
        frc=if_ftp_upload(urlbuf,(unsigned char*)"uploaded-body",13,err,sizeof(err));
        printf("ftp upload rc=%d err=%s\n",frc,err);
        CHECK(frc==0,"ftp live upload");
        int64_t fsize=-1;
        frc=if_ftp_size(urlbuf,&fsize,err,sizeof(err));
        printf("ftp size rc=%d size=%lld err=%s\n",frc,(long long)fsize,err);
        CHECK(frc==0&&fsize==13,"ftp live size");
        frc=if_ftp_download(urlbuf,"/tmp/illca-special-test/ftp-downloaded.txt",false,err,sizeof(err));
        CHECK(frc==0,"ftp live download to file");
        int ftp_dl_id=0;
        snprintf(urlbuf,sizeof(urlbuf),"%s/hello.txt",ftp_url);
        CHECK(if_download_add(urlbuf,"/tmp/illca-special-test","ftp-hello.txt",&ftp_dl_id)==0,"download manager ftp add");
        int drc=if_download_run(ftp_dl_id,err,sizeof(err));
        printf("download manager ftp rc=%d err=%s\n",drc,err);
        CHECK(drc==0,"download manager ftp run");
    }
    if(do_tor){
        IllcaSpecialBuf tor_json; bufinit(&tor_json);
        int trc=if_tor_consensus_info(&tor_json,err,sizeof(err));
        printf("tor consensus rc=%d err=%s json=%s\n",trc,err,bufstr(&tor_json));
        CHECK(trc==0,"tor consensus fetch");
        buffree(&tor_json);
        IllcaSpecialBuf check_json; bufinit(&check_json);
        trc=if_tor_check(&check_json,err,sizeof(err));
        printf("tor check rc=%d err=%s json=%s\n",trc,err,bufstr(&check_json));
        CHECK(trc==0,"tor circuit clearnet fetch");
        buffree(&check_json);
    }
    if(onion_url){
        char host[128]; snprintf(host,sizeof(host),"%s",onion_url);
        char* scheme=strstr(host,"://"); char* h=scheme?scheme+3:host;
        char* slash=strchr(h,'/'); if(slash)*slash=0;
        IllcaSpecialBuf desc_json; bufinit(&desc_json);
        int orc=if_tor_onion_descriptor_info(h,&desc_json,err,sizeof(err));
        printf("onion descriptor rc=%d err=%s json=%s\n",orc,err,bufstr(&desc_json));
        CHECK(orc==0,"onion descriptor fetch decrypt");
        buffree(&desc_json);
        int status=0; IllcaSpecialBuf obody; bufinit(&obody);
        orc=if_tor_fetch(onion_url,&status,&obody,err,sizeof(err));
        printf("onion fetch rc=%d status=%d err=%s bodyBytes=%zu head=%.200s\n",orc,status,err,obody.len,bufstr(&obody));
        CHECK(orc==0&&status>=200&&status<400,"onion fetch");
        buffree(&obody);
    }
    printf("test_special: %d checks, %d fails\n",checks,fails);
    return fails?1:0;
}
