# porchserve

[![CI](https://github.com/port1991/porchserve/actions/workflows/ci.yml/badge.svg)](https://github.com/port1991/porchserve/actions/workflows/ci.yml)

A small static HTTP file server with directory listings, written in Blood. It serves files from one directory, with MIME types, byte ranges, gzip, ETags and protection against path traversal and symlinks that leave the root.

porchserve is an independent project by zatoshi.dev, built with the Blood programming language. It is not affiliated with or endorsed by the Blood project.

![Directory listing served by porchserve](examples/listing.png)

## Features

- **Static files.** Serves `index.html` when a directory has one, otherwise a directory listing. A directory URL without a trailing slash gets a `301` redirect.
- **Directory listing.** An HTML page with breadcrumbs, human-readable sizes and UTC modification times. Turn it off with `--no-listing` (directories then return `403`).
- **Path traversal protection.** `..` segments, including percent-encoded ones such as `%2e%2e` and `..%2f`, are rejected with `403`. Malformed escapes and NUL bytes get `400`.
- **Symlink protection.** A symlink is followed only if its resolved target stays inside the served root. Links that point outside, including links to directories, return `403`. `--follow-outside` turns this check off.
- **MIME types.** A built-in table for common web, text, image, audio, video and font types. Unknown types are `application/octet-stream`.
- **Byte ranges.** Single ranges (`bytes=a-b`, `bytes=a-`, `bytes=-n`) return `206 Partial Content`; unsatisfiable ranges return `416`. Multi-range requests get the full file.
- **gzip.** Compresses text, JSON, XML, SVG and similar responses when the client sends `Accept-Encoding: gzip`.
- **Caching.** Sends an `ETag` based on size and modification time and answers `If-None-Match` with `304 Not Modified`.
- **Concurrency.** One thread per connection. Only `GET` and `HEAD` are allowed; other methods get `405`.

## Install

Install Blood 0.0.26:

```sh
curl -fsSL https://blood-lang.org/install.sh | sh
```

Then build:

```sh
git clone https://github.com/port1991/porchserve
cd porchserve
blood build porchserve.main -o porchserve
./porchserve examples/site
```

Open http://127.0.0.1:8080/.

## Usage

```text
porchserve - a static file server with directory listing, written in Blood

Usage: porchserve [OPTIONS] [DIRECTORY]

Options:
  -p, --port PORT        port to listen on (default 8080; 0 picks a free port)
  -b, --bind ADDRESS     IPv4 address to bind (default 127.0.0.1)
      --no-listing       return 403 instead of a directory listing
      --no-gzip          do not compress responses
      --follow-outside   serve symlinks that point outside the root (off by default)
  -q, --quiet            do not log requests
  -h, --help             show this help
  -V, --version          show the version
```

The default bind address is `127.0.0.1`, so the server is only reachable from the same machine unless you pass `-b 0.0.0.0`.

## Demo

`examples/demo.sh` starts the server on [`examples/site`](examples/site), runs these requests with curl and stops it again. Real output:

```text
$ curl -s -D - -o /dev/null http://127.0.0.1:18095/
HTTP/1.1 200 OK
Content-Type: text/html; charset=utf-8
Content-Length: 256
Vary: Accept-Encoding
Accept-Ranges: bytes
ETag: "256-1798587547483608320"
X-Content-Type-Options: nosniff
Connection: close

$ curl -s -o /dev/null -D - http://127.0.0.1:18095/docs
HTTP/1.1 301 Moved Permanently
Location: /docs/
$ curl -s http://127.0.0.1:18095/docs/   (directory listing, HTML shortened)
<title>Index of /docs/</title>
<a href="/">root</a>
<a href="/docs/">docs</a>
<a href="../">../</a>
<a href="data.json">data.json</a>
<a href="guide.md">guide.md</a>
$ curl -s -H 'Range: bytes=0-43' http://127.0.0.1:18095/big.txt
HTTP/1.1 206 Partial Content
Content-Range: bytes 0-43/54000

The quick brown fox jumps over the lazy dog.
$ curl -s -o /dev/null -w ... -H 'Accept-Encoding: gzip' http://127.0.0.1:18095/big.txt
plain: 54000 bytes
gzip:  237 bytes
$ curl -s -o /dev/null -w '%{http_code}' -H 'If-None-Match: "82-1798587547483608320"' http://127.0.0.1:18095/style.css
304
$ curl -s -o /dev/null -w '%{http_code}' --path-as-is 'http://127.0.0.1:18095/../../etc/passwd'
403
$ curl -s -o /dev/null -w '%{http_code}' --path-as-is 'http://127.0.0.1:18095/..%2f..%2fetc/passwd'
403
$ curl -s -o /dev/null -w '%{http_code}' --path-as-is 'http://127.0.0.1:18095/missing.txt'
404
$ curl -s -o /dev/null -w '%{http_code}' -X POST http://127.0.0.1:18095/
405
```

Symlinks were checked separately with a link inside the root (`sub/inner.txt -> a file.txt`, served with `200`) and links that leave it (`leak.txt -> /tmp/.../secret.txt`, `outdir -> ../outside`, `etcdir -> /etc`), which all returned `403`.

## Benchmark

Measured with `wrk` 4.1.0 (Debian package) on an Intel Xeon box with 8 CPUs, loopback only, median of 3 runs of 5 seconds each. Compared against `python3 -m http.server` (Python 3.13.5, `ThreadingHTTPServer`). Both servers close the connection after each response, and requests were sent without `Accept-Encoding`, so gzip was not involved.

| Request | Connections | porchserve req/s | python req/s |
| --- | ---: | ---: | ---: |
| `small.txt` (136 B) | 1 | 541 | 488 |
| `medium.txt` (108 KB) | 1 | 561 | 407 |
| `large.bin` (8 MB) | 1 | 85 | 72 |
| `many/` listing (200 files) | 1 | 247 | 268 |
| `small.txt` (136 B) | 16 | 1,215 | 667 |
| `medium.txt` (108 KB) | 16 | 1,056 | 553 |
| `large.bin` (8 MB) | 16 | 313 | 218 |
| `many/` listing (200 files) | 16 | 647 | 423 |

porchserve was faster in every case except the directory listing with one connection, where Python was slightly ahead. With 16 connections it was roughly 1.4x to 1.9x faster. The numbers vary between runs on a shared machine (see [`examples/benchmark-raw.txt`](examples/benchmark-raw.txt)), so treat them as a rough comparison, not a precise ranking. porchserve does not support keep-alive, HTTP/2 or TLS, so it is not meant to compete with production servers such as nginx.

## Tests

```sh
blood check
blood lint
blood test
```

There are 10 unit tests covering request parsing, percent-decoding, MIME types, byte ranges, HTML escaping, URL encoding, size and date formatting, argument parsing and error pages. Path traversal, symlink handling and the HTTP responses are covered by the end-to-end demo above, because Blood tests cannot request filesystem access.

## Limitations

- HTTP/1.1 responses always send `Connection: close`; there is no keep-alive.
- Only `GET` and `HEAD`, IPv4 only, no TLS.
- Only one byte range per request.
- Whole files are read into memory before sending.

## Related projects

[BloodExpress](https://github.com/EdwardJoke/BloodExpress) is another HTTP server written in Blood, aimed at file sharing.

## License

MIT. Copyright (c) 2026 MadScientist / zatoshi.dev.
