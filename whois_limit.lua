local limit_count = require "resty.limit.count"

local lim, err = limit_count.new("whois_limit", 100, 86400)
if not lim then
    ngx.log(ngx.ERR, "failed to instantiate resty.limit.count: ", err)
    return ngx.exit(500)
end

local client_ip = ngx.var.remote_addr
local xff = ngx.var.http_x_forwarded_for
if xff then
    client_ip = string.match(xff, "([^,%s]+)") or client_ip
end

local delay, remaining = lim:incoming(client_ip, true)

if not delay then
    if remaining == "rejected" then
        ngx.status = 429
        ngx.header["X-RateLimit-Limit"] = "100"
        ngx.header["X-RateLimit-Remaining"] = "0"
        ngx.say(cjson.encode({
            success = false,
            message = "You've hit the daily request limit (100 requests/day)."
        }))
        return ngx.exit(429)
    end
    ngx.log(ngx.ERR, "failed to limit count: ", remaining)
    return ngx.exit(500)
end

ngx.header["X-RateLimit-Limit"] = "100"
ngx.header["X-RateLimit-Remaining"] = tostring(remaining)
