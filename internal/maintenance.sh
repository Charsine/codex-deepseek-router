#!/bin/sh
set -u
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
update=0;cleanup=0
sh "$here/update-keywords.sh" || update=$?
sh "$here/invoke-deepseek.sh" cleanup || cleanup=$?
[ "$update" -eq 0 ] && [ "$cleanup" -eq 0 ]

