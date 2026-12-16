local timetable = require "luatz.timetable"

-- Supported MaxMind GeoLite2 locales + shorthand aliases
local lang_map = {
    en = "en",
    ru = "ru",
    de = "de",
    ja = "ja",
    zh = "zh-CN",
    ["zh-cn"] = "zh-CN",
    fr = "fr",
    es = "es",
    pt = "pt-BR",
    ["pt-br"] = "pt-BR"
}

local args = ngx.req.get_uri_args()
local req_lang = args.lang and string.lower(args.lang) or "en"
local lang = lang_map[req_lang] or "en"

-- Helper to pick requested language with English fallback
local function get_name(node)
    if not node or not node.names then return nil end
    return node.names[lang] or node.names.en
end

local target_ip = string.match(ngx.var.uri, "^/[^/]+/([^/]+)")

if not target_ip or target_ip == "" then
    local xff = ngx.var.http_x_forwarded_for
    if xff then
        target_ip = string.match(xff, "([^,%s]+)")
    else
        target_ip = ngx.var.remote_addr
    end
end

local city_res, err = geo.lookup(target_ip, nil, "city")
local asn_res, _    = geo.lookup(target_ip, nil, "asn")

if not city_res then
    ngx.status = 400
    ngx.say(cjson.encode({
        ip = target_ip,
        success = false,
        message = err or "Invalid IP address or private/local range"
    }))
    return
end

local function build_timezone(tz_id)
    if not tz_id then return {} end
    local ok, tz = pcall(tz_db.get_tz, tz_id)
    if not ok or not tz then
        return { id = tz_id }
    end

    local now_utc = ngx.now()
    local info = tz:find_current(now_utc)
    local offset = info.gmtoff
    local local_tt = timetable.new_from_timestamp(now_utc + offset)

    local sign = offset >= 0 and "+" or "-"
    local abs_off = math.abs(offset)
    local hrs = math.floor(abs_off / 3600)
    local mins = math.floor((abs_off % 3600) / 60)
    local utc_str = string.format("%s%02d:%02d", sign, hrs, mins)

    local current_time = string.format(
        "%04d-%02d-%02dT%02d:%02d:%02d%s",
        local_tt.year, local_tt.month, local_tt.day,
        local_tt.hour, local_tt.min, math.floor(local_tt.sec),
        utc_str
    )

    return {
        id = tz_id,
        abbr = info.abbr,
        is_dst = info.isdst,
        offset = offset,
        utc = utc_str,
        current_time = current_time
    }
end

local function is_hosting(org)
    if not org then return false end
    local lower_org = string.lower(org)
    local providers = { "amazon", "google", "microsoft", "digitalocean", "hetzner", "ovh", "linode", "vultr", "cloudflare" }
    for _, p in ipairs(providers) do
        if string.find(lower_org, p, 1, true) then return true end
    end
    return false
end

local org_name = asn_res and asn_res.autonomous_system_organization or nil
local cc = city_res.country and city_res.country.iso_code or nil
local meta = (cc and countries[cc]) or {}

local payload = {
    ip = target_ip,
    success = true,
    type = string.find(target_ip, ":") and "IPv6" or "IPv4",
    continent = get_name(city_res.continent),
    continent_code = city_res.continent and city_res.continent.code or nil,
    country = get_name(city_res.country),
    country_code = cc,
    region = city_res.subdivisions and get_name(city_res.subdivisions[1]) or nil,
    region_code = city_res.subdivisions and city_res.subdivisions[1].iso_code or nil,
    city = get_name(city_res.city),
    latitude = city_res.location and city_res.location.latitude or nil,
    longitude = city_res.location and city_res.location.longitude or nil,
    is_eu = city_res.country and city_res.country.is_in_european_union or false,
    postal = city_res.postal and city_res.postal.code or nil,
    calling_code = meta.calling_code,
    capital = meta.capital,
    borders = meta.borders,
    flag = meta.flag,
    connection = {
        asn = asn_res and asn_res.autonomous_system_number or nil,
        org = org_name,
        isp = org_name
    },
    timezone = build_timezone(city_res.location and city_res.location.time_zone or nil),
    currency = meta.currency,
    security = {
        hosting = is_hosting(org_name),
        proxy = false,
        vpn = false,
        tor = false
    }
}

-- Support "?fields=" filtering
if args.fields then
    local filtered = {}
    for field in string.gmatch(args.fields, "([^,]+)") do
        if payload[field] ~= nil then
            filtered[field] = payload[field]
        end
    end
    payload = filtered
end

ngx.say(cjson.encode(payload))
