BEGIN{printf "\""}
{if(NR>1)printf "\\n";for(i=1;i<=length($0);i++){c=substr($0,i,1);if(c=="\\")printf "\\\\";else if(c=="\"")printf "\\\"";else if(c=="\t")printf "\\t";else if(c=="\r")printf "\\r";else if(c~/[[:cntrl:]]/)exit 2;else printf "%s",c}}
END{printf "\""}

