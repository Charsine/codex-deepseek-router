# POSIX awk JSON response parser. Emit only selected fields; no raw reasoning.
function fail(){bad=1;exit 2}
function ws(){while(p<=length(s)&&substr(s,p,1)~/[ \t\r\n]/)p++}
function hex4(x,i,n,v,c){if(length(x)!=4)fail();n=0;for(i=1;i<=4;i++){c=tolower(substr(x,i,1));v=index("0123456789abcdef",c)-1;if(v<0)fail();n=n*16+v}return n}
function utf8(n){if(n==0)fail();if(n<128)return sprintf("%c",n);if(n<2048)return sprintf("%c%c",192+int(n/64),128+n%64);if(n<65536)return sprintf("%c%c%c",224+int(n/4096),128+int(n/64)%64,128+n%64);return sprintf("%c%c%c%c",240+int(n/262144),128+int(n/4096)%64,128+int(n/64)%64,128+n%64)}
function str(c,x,n,m,v){if(substr(s,p++,1)!="\"")fail();v="";while(p<=length(s)){c=substr(s,p++,1);if(c=="\"")return v;if(c=="\\"){x=substr(s,p++,1);if(x=="\""||x=="\\"||x=="/")c=x;else if(x=="n")c="\n";else if(x=="r")c="\r";else if(x=="t")c="\t";else if(x=="b")c=sprintf("%c",8);else if(x=="f")c=sprintf("%c",12);else if(x=="u"){n=hex4(substr(s,p,4));p+=4;if(n>=55296&&n<=56319){if(substr(s,p,2)!="\\u")fail();p+=2;m=hex4(substr(s,p,4));p+=4;if(m<56320||m>57343)fail();n=65536+(n-55296)*1024+m-56320}else if(n>=56320&&n<=57343)fail();c=utf8(n)}else fail()}else if(c~/[[:cntrl:]]/)fail();v=v c}fail()}
function val(path,dep,c,k,n,a,x,t){if(dep>64)fail();ws();c=substr(s,p,1);if(c=="{"){p++;ws();if(substr(s,p,1)=="}"){p++;return};while(1){ws();k=str();gsub(/~/,"~0",k);gsub(/\//,"~1",k);ws();if(substr(s,p++,1)!=":")fail();val(path "/" k,dep+1);ws();c=substr(s,p++,1);if(c=="}")return;if(c!=",")fail()}}
else if(c=="["){p++;n=0;ws();if(substr(s,p,1)=="]"){p++;return};while(1){val(path "/" n++,dep+1);ws();c=substr(s,p++,1);if(c=="]")return;if(c!=",")fail()}}
else {if(c=="\""){x=str();t="string"}else{a=substr(s,p);if(match(a,/^(true|false|null|-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?)/)==0)fail();x=substr(a,1,RLENGTH);p+=RLENGTH;t="literal"}if(path in wanted){if(path in v)fail();v[path]=x;types[path]=t}}}
function parse(line,k){for(k in v)delete v[k];for(k in types)delete types[k];s=line;p=1;val("",0);ws();if(p<=length(s))fail()}
function put(name,value){printf "%s",value > (out "/" name);close(out "/" name)}
BEGIN{split("/type /sessionId /reason/kind /answer /text /code /choices/0/message/content /choices/0/finish_reason /usage/prompt_tokens /usage/completion_tokens /usage/total_tokens",w," ");for(i in w)wanted[w[i]]=1}
kind=="dsh"{parse($0);if(v["/type"]=="session"){if(sid!="")fail();sid=v["/sessionId"]}else if(v["/type"]=="final"){if(fseen++)fail();fsid=v["/sessionId"];reason=v["/reason/kind"];answer=v["/answer"];if(answer=="")answer=v["/text"]}else if(v["/type"]=="error"){code=v["/code"]}next}
{doc=doc $0 "\n"}
END{
 if(bad)exit 2
 if(kind=="dsh"){
  if(reason=="content_filter"||reason=="refused"||reason=="safety"||code=="CONTENT_FILTER"||code=="REFUSAL"){put("status","REFUSED");exit}
  if(code=="ECONNRESET"||code=="ETIMEDOUT"||code=="ENOTFOUND"||code=="EAI_AGAIN"||code=="ECONNREFUSED"){put("status","NETWORK");exit}
  if(!fseen||sid==""||sid!=fsid||reason!="completed"||answer==""){put("status","DSH_FAILED_CHECK_WORKSPACE");exit}
  put("session",sid);put("answer",answer);put("status","OK")
 }else{
  parse(doc);reason=v["/choices/0/finish_reason"];answer=v["/choices/0/message/content"]
  if(reason=="content_filter"){put("status","REFUSED");exit}
  if(reason!="stop"||types["/choices/0/message/content"]!="string"||answer==""){put("status","INCOMPLETE_RESULT");exit}
  put("answer",answer);put("status","OK")
  for(i=1;i<=3;i++){k=(i==1?"prompt_tokens":i==2?"completion_tokens":"total_tokens");x=v["/usage/" k];if(x~/^[0-9]+$/)put(k,x)}
 }
}

