# Lua IP Whois

An OpenResty endpoint that returns geolocation and network information for an IP address using MaxMind GeoLite2 databases.

## Demo

Try the [live IP address lookup](https://myrveln.se/whois) to look up an IPv4 or IPv6 address or check your own public IP.

## Files

- `whois.lua` handles the request and builds the JSON response.
- `whois_limit.lua` applies a daily per-client request limit.
- `whois_countries.lua` provides country metadata such as calling codes, currencies, flags, and borders.
- `ui/` contains the optional single-page lookup tool and API docs.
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

## Optional: lookup page and docs

The example serves a single page at `/` using [lua-resty-template](https://github.com/bungle/lua-resty-template). The Tools section uses the same-origin JSON API, and Docs describes the endpoint and query options. Lookups only run when a visitor clicks **Look up** or **Use my IP**, and use the same rate limit as direct API calls.

1. Copy `ui/index.html` and `ui/lookup.js` to `/etc/nginx/lua/ui/`, or update `template_root` and the JavaScript `alias` to match your deployment.
2. Add the two UI locations from `nginx-example.conf` to your server. If `/` already serves your website, change only the page's location to a free path, such as `location = /ip`. API-only deployments can omit both UI locations.
3. Check that `lua_package_path` can find `resty/template.lua`. For a checkout at `/etc/openresty/lua/lua-resty-template`, the entry is `/etc/openresty/lua/lua-resty-template/lib/?.lua`; point it at the directory containing `resty/` if your install is laid out differently.
4. Set `$whois_ui_api_path` to your JSON endpoint path, such as `/vem` (no trailing slash). Keep the page and JSON endpoint on distinct paths so **Use my IP** calls the API, not the page. Validate and reload OpenResty.

The example uses `template.render(...)`, which also works on older `lua-resty-template` versions that do not provide `render_file(...)`.

For a public deployment, set `$whois_ui_canonical_url` to the full HTTPS URL of the UI (not the JSON endpoint), and use that URL in internal links and your sitemap if you have one. Leave it empty for local deployments.

## Usage

```text
GET /whois/8.8.8.8
GET /whois/8.8.8.8?lang=de
GET /whois/8.8.8.8?fields=ip,country,country_code,city
GET /whois/8.8.8.8?meta=1&fields=ip,accuracy_radius,meta
```

The `lang` parameter supports `en`, `ru`, `de`, `ja`, `zh`/`zh-cn`, `fr`, `es`, and `pt`/`pt-br`. The optional comma-separated `fields` parameter limits the top-level fields in the response.

When available, `accuracy_radius` is GeoLite2's estimated radius in kilometers around the returned coordinates, not a guarantee of the visitor's location. `?meta=1` adds the database source. If using `fields`, include `meta` to keep it in the response.

`connection.org` is the ASN organization, not necessarily the visitor's ISP. The API does not infer an ISP or domain from it.

If the request path does not contain an IP address, the handler looks up the connection's remote address. The service does not trust `X-Forwarded-For` directly. If OpenResty is behind a reverse proxy, configure the Nginx real-IP module with only your trusted proxy addresses so `$remote_addr` contains the verified client address; never trust forwarded headers from arbitrary clients.

The example rate limit is 100 requests per remote IP per day. Configure real-IP handling as described above when operating behind a proxy. Adjust the limit and shared-dictionary name together in `whois_limit.lua` and `nginx-example.conf`.

The response does not currently include proxy, VPN, Tor, or hosting classifications. Those require a reliable, maintained data source; organization-name heuristics and hard-coded `false` values would be misleading.

The example disables Nginx access logging for the lookup location because request paths contain queried IP addresses. If you enable access logging, avoid logging the request URI and apply an appropriate retention policy.

## Optional: self-host flag SVGs

The API returns `flag.emoji` and `flag.emoji_unicode` without any hosted assets. To also return `flag.img`:

1. Copy the SVGs from either `flags/4x3/` or `flags/1x1/` in a pinned [flag-icons](https://github.com/lipis/flag-icons) release directly into `/etc/openresty/flags/`. For example, the file should be `/etc/openresty/flags/ad.svg`, not in an additional subdirectory. Keep the MIT copyright and license notice with the distribution.
2. Enable the two example flag locations inside your site's `server` block and `set $whois_flag_base_url "/flags/";` inside the lookup location (for example, `/vem` on an existing deployment). The URL prefix must end in `/`. The response uses origin-relative image URLs with this setting; use a fixed absolute base URL if clients need to resolve them from another origin.
3. Check and reload OpenResty, then verify `/flags/ad.svg` returns `200` with `Content-Type: image/svg+xml`. Only enable image URLs if the deployed assets cover the countries your service returns.

## Development checks

Run the focused Lua handler tests from the repository root with:

```sh
lua tests/test_whois.lua
```
