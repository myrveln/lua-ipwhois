# Lua IP Whois

An OpenResty endpoint that returns geolocation and network information for an IP address using MaxMind GeoLite2 databases.

## Files

- `whois.lua` handles the request and builds the JSON response.
- `whois_limit.lua` applies a daily per-client request limit.
- `whois_countries.lua` provides country metadata such as calling codes, currencies, flags, and borders.
- `nginx-example.conf` shows a complete example configuration.

## Requirements

- OpenResty with LuaJIT.
- Lua modules: `lua-resty-maxminddb`, `lua-resty-limit-traffic`, `luatz`, and `lua-cjson`.
- MaxMind GeoLite2 City and ASN database files. Obtain them from MaxMind and place them at the paths configured in `nginx-example.conf`, or change those paths to match your installation.

## Installation

1. Copy `whois.lua`, `whois_limit.lua`, and `whois_countries.lua` to `/etc/nginx/lua/` (or update the paths in the example).
2. Merge the `http` and `server` configuration from `nginx-example.conf` into your OpenResty configuration. Do not nest an `http` block inside an existing `http` block; place the Lua directives and shared dictionary in the existing `http` context and the `location` inside the desired `server`.
3. Ensure the `lua_package_path`, Lua C module path, and GeoLite2 database paths match your system.
4. Validate and reload OpenResty, for example with `openresty -t` followed by `openresty -s reload`.

The example serves the endpoint at `/whois/<ip>`. The Lua handler accepts any single path segment before the IP address, so if you change the Nginx location to `/lookup`, requests can use `/lookup/<ip>` without changing the Lua file.

## Usage

```text
GET /whois/8.8.8.8
GET /whois/8.8.8.8?lang=de
GET /whois/8.8.8.8?fields=ip,country,country_code,city
```

The `lang` parameter supports `en`, `ru`, `de`, `ja`, `zh`/`zh-cn`, `fr`, `es`, and `pt`/`pt-br`. The optional comma-separated `fields` parameter limits the top-level fields in the response.

If the request path does not contain an IP address, the handler uses the first address in `X-Forwarded-For`, falling back to the remote address. Configure trusted-proxy handling appropriately before relying on forwarded client addresses.

The example rate limit is 100 requests per client IP per day. Adjust the limit and shared-dictionary name together in `whois_limit.lua` and `nginx-example.conf`.
