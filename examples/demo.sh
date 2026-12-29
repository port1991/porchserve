#!/bin/sh
# End-to-end demo: starts porchserve on the bundled site, exercises it with curl, then stops it.
set -u
cd "$(dirname "$0")/.."
PORT=18095
./porchserve -p "$PORT" -q examples/site >/tmp/porchserve-demo.log 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null' EXIT
sleep 0.7
B="http://127.0.0.1:$PORT"
show() { printf '$ curl %s\n' "$*"; }

show "-s -D - -o /dev/null $B/"
curl -s -D - -o /dev/null "$B/" | tr -d '\r'

show "-s -o /dev/null -D - $B/docs"
curl -s -o /dev/null -D - "$B/docs" | tr -d '\r' | grep -E '^(HTTP|Location)'

show "-s $B/docs/   (directory listing, HTML shortened)"
curl -s "$B/docs/" | grep -o '<title>[^<]*</title>\|<a href="[^"]*">[^<]*</a>' 

show "-s -H 'Range: bytes=0-43' $B/big.txt"
curl -s -D - -H 'Range: bytes=0-43' "$B/big.txt" | tr -d '\r' | grep -E '^(HTTP|Content-Range)' 
echo
curl -s -H 'Range: bytes=0-43' "$B/big.txt"; echo

show "-s -o /dev/null -w ... -H 'Accept-Encoding: gzip' $B/big.txt"
printf 'plain: '; curl -s -o /dev/null -w '%{size_download} bytes\n' "$B/big.txt"
printf 'gzip:  '; curl -s -o /dev/null -w '%{size_download} bytes\n' -H 'Accept-Encoding: gzip' "$B/big.txt"

E=$(curl -s -D - -o /dev/null "$B/style.css" | tr -d '\r' | awk -F': ' 'tolower($1)=="etag"{print $2}')
show "-s -o /dev/null -w '%{http_code}' -H 'If-None-Match: $E' $B/style.css"
curl -s -o /dev/null -w '%{http_code}\n' -H "If-None-Match: $E" "$B/style.css"

for u in '/../../etc/passwd' '/..%2f..%2fetc/passwd' '/missing.txt'; do
  show "-s -o /dev/null -w '%{http_code}' --path-as-is '$B$u'"
  curl -s -o /dev/null -w '%{http_code}\n' --path-as-is "$B$u"
done

show "-s -o /dev/null -w '%{http_code}' -X POST $B/"
curl -s -o /dev/null -w '%{http_code}\n' -X POST "$B/"
