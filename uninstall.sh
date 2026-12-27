#!/bin/sh
set -eu
here=$(CDPATH= cd "$(dirname "$0")" && pwd)
sh "$here/manage.sh" uninstall
sh "$here/schedule-keywords.sh" --remove
