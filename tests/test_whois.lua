package.preload["luatz.timetable"] = function()
    return {
        new_from_timestamp = function()
            return { year = 2026, month = 1, day = 1, hour = 0, min = 0, sec = 0 }
        end
    }
end

local function run_whois(options)
    local response
    local looked_up_ip

    ngx = {
        HTTP_BAD_REQUEST = 400,
        req = {
            get_uri_args = function(max_args)
                assert(max_args == 20)
                return options.args or {}, options.args_err
            end
        },
        var = {
            uri = options.uri or "/whois",
            remote_addr = options.remote_addr,
            http_x_forwarded_for = options.forwarded_for,
            whois_flag_base_url = options.flag_base_url
        },
        status = 200,
        say = function(value) response = value end,
        exit = function(status) return status end,
        now = function() return 0 end
    }
    cjson = { encode = function(value) return value end }
    geo = {
        lookup = function(ip, _, database)
            looked_up_ip = ip
            if database == "city" then
                return options.city, options.lookup_error
            end
            return options.asn
        end
    }
    tz_db = {}

    dofile("whois.lua")
    return response, looked_up_ip, ngx.status
end

local city = {
    country = {
        iso_code = "US",
        names = { en = "United States" }
    },
    subdivisions = {}
}

local response, looked_up_ip, status = run_whois({
    remote_addr = "198.51.100.10",
    forwarded_for = "203.0.113.15",
    city = city
})
assert(status == 200)
assert(looked_up_ip == "198.51.100.10")
assert(response.ip == "198.51.100.10")
assert(response.calling_code == "1")
assert(response.flag.emoji == "\240\159\135\186\240\159\135\184")
assert(response.flag.emoji_unicode == "U+1F1FA U+1F1F8")
assert(response.flag.img == nil)
assert(response.meta == nil and response.accuracy_radius == nil)
assert(_G.countries == nil)
assert(response.region == nil and response.region_code == nil)
assert(response.security == nil)
assert(response.connection.isp == nil)

response, looked_up_ip, status = run_whois({
    uri = "/lookup/203.0.113.8",
    remote_addr = "198.51.100.10",
    city = city
})
assert(status == 200)
assert(looked_up_ip == "203.0.113.8")

response, _, status = run_whois({
    remote_addr = "198.51.100.10",
    city = { country = city.country, location = { accuracy_radius = 25 } },
    asn = { autonomous_system_number = 64500, autonomous_system_organization = "Example ASN" },
    args = { meta = "1", fields = "accuracy_radius,flag,connection,meta" },
    flag_base_url = "/flags/"
})
assert(status == 200 and response.ip == nil)
assert(response.accuracy_radius == 25 and response.flag.img == "/flags/us.svg")
assert(response.connection.org == "Example ASN")
assert(response.connection.isp == nil and response.connection.domain == nil)
assert(response.meta.source == "MaxMind GeoLite2")

response, looked_up_ip, status = run_whois({
    remote_addr = "198.51.100.10",
    args = { meta = "yes" }
})
assert(status == 400 and not response.success and looked_up_ip == nil)

response, looked_up_ip, status = run_whois({
    remote_addr = "198.51.100.10",
    args = { lang = { "en", "de" } }
})
assert(status == 400)
assert(response.success == false)
assert(response.message == "lang must be provided once as a string")
assert(looked_up_ip == nil)

response, looked_up_ip, status = run_whois({
    remote_addr = "198.51.100.10",
    args_err = "truncated"
})
assert(status == 400)
assert(response.message == "Too many query parameters")
assert(looked_up_ip == nil)

local limited_ip
package.preload["resty.limit.count"] = function()
    return {
        new = function(shared_dict, limit, period)
            assert(shared_dict == "whois_limit")
            assert(limit == 100 and period == 86400)
            return {
                incoming = function(_, ip)
                    limited_ip = ip
                    return 0, 99
                end
            }
        end
    }
end

ngx = {
    ERR = "ERR",
    var = {
        remote_addr = "198.51.100.10",
        http_x_forwarded_for = "203.0.113.15"
    },
    header = {},
    log = function() end,
    say = function() end,
    exit = function(status) return status end
}
dofile("whois_limit.lua")
assert(limited_ip == "198.51.100.10")

print("whois tests passed")
