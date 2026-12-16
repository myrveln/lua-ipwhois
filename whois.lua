local timetable = require "luatz.timetable"
local countries = require "whois_countries"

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

local args, args_err = ngx.req.get_uri_args(20)

local function bad_request(message)
    ngx.status = ngx.HTTP_BAD_REQUEST
    ngx.say(cjson.encode({
        success = false,
        message = message
    }))
    return ngx.exit(ngx.HTTP_BAD_REQUEST)
end

if args_err == "truncated" then
    return bad_request("Too many query parameters")
end

local function get_string_arg(name)
    local value = args[name]
    if value == nil then return nil end
    if type(value) ~= "string" then
        return nil, name .. " must be provided once as a string"
    end
    return value
end

local req_lang, lang_err = get_string_arg("lang")
if lang_err then
    return bad_request(lang_err)
end

local fields, fields_err = get_string_arg("fields")
if fields_err then
    return bad_request(fields_err)
end

if fields and #fields > 512 then
    return bad_request("The fields parameter is too long")
end

local include_meta, meta_err = get_string_arg("meta")
if meta_err then
    return bad_request(meta_err)
end
if include_meta and include_meta ~= "0" and include_meta ~= "1" then
    return bad_request("The meta parameter must be 0 or 1")
end

req_lang = req_lang and string.lower(req_lang) or "en"
local lang = lang_map[req_lang] or "en"

-- Helper to pick requested language with English fallback
local function get_name(node)
    if not node or not node.names then return nil end
    return node.names[lang] or node.names.en
end

local target_ip = string.match(ngx.var.uri, "^/[^/]+/([^/]+)")

if not target_ip or target_ip == "" then
    target_ip = ngx.var.remote_addr
end

if not target_ip or target_ip == "" then
    return bad_request("No IP address was provided")
end

local city_res, err = geo.lookup(target_ip, nil, "city")
local asn_res = geo.lookup(target_ip, nil, "asn")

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

local org_name = asn_res and asn_res.autonomous_system_organization or nil
local cc = city_res.country and city_res.country.iso_code or nil
local meta = (cc and countries[cc]) or {}
local subdivision = city_res.subdivisions and city_res.subdivisions[1]
local location = city_res.location
local flag
if meta.flag then
    local base_url = ngx.var.whois_flag_base_url
    flag = {
        emoji = meta.flag.emoji,
        emoji_unicode = meta.flag.emoji_unicode,
        img = base_url and base_url ~= "" and base_url .. string.lower(cc) .. ".svg" or nil
    }
end

local payload = {
    ip = target_ip,
    success = true,
    type = string.find(target_ip, ":") and "IPv6" or "IPv4",
    continent = get_name(city_res.continent),
    continent_code = city_res.continent and city_res.continent.code or nil,
    country = get_name(city_res.country),
    country_code = cc,
    region = get_name(subdivision),
    region_code = subdivision and subdivision.iso_code or nil,
    city = get_name(city_res.city),
    latitude = location and location.latitude or nil,
    longitude = location and location.longitude or nil,
    accuracy_radius = location and location.accuracy_radius or nil,
    is_eu = city_res.country and city_res.country.is_in_european_union or false,
    postal = city_res.postal and city_res.postal.code or nil,
    calling_code = meta.calling_code,
    capital = meta.capital,
    borders = meta.borders,
    flag = flag,
    connection = {
        asn = asn_res and asn_res.autonomous_system_number or nil,
        org = org_name
    },
    timezone = build_timezone(location and location.time_zone or nil),
    currency = meta.currency
}

if include_meta == "1" then
    payload.meta = {
        source = "MaxMind GeoLite2"
    }
end

-- Support "?fields=" filtering
if fields then
    local filtered = {}
    for field in string.gmatch(fields, "([^,]+)") do
        if payload[field] ~= nil then
            filtered[field] = payload[field]
        end
    end
    payload = filtered
end

ngx.say(cjson.encode(payload))
