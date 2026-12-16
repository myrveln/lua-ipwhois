"use strict";

const form = document.querySelector("#lookup");
const input = document.querySelector("#ip");
const myIp = document.querySelector("#my-ip");
const status = document.querySelector("#status");
const result = document.querySelector("#result");
const buttons = form.querySelectorAll("button");

function showStatus(message, isError = false) {
    status.textContent = message;
    status.toggleAttribute("data-error", isError);
}

function isIp(value) {
    if (/^\d{1,3}(\.\d{1,3}){3}$/.test(value)) {
        return value.split(".").every(part => Number(part) <= 255);
    }
    if (!value.includes(":") || !/^[0-9a-f:.]+$/i.test(value)) {
        return false;
    }
    try {
        new URL(`http://[${value}]/`);
        return true;
    } catch (error) {
        if (!(error instanceof TypeError)) throw error;
        return false;
    }
}

function showResult(data) {
    const location = [data.city, data.region, data.country].filter(Boolean).join(", ");
    const network = [data.connection?.asn && `AS${data.connection.asn}`, data.connection?.org]
        .filter(Boolean).join(" · ");
    const values = {
        ip: data.ip,
        location: [data.flag?.emoji, location].filter(Boolean).join(" "),
        network,
        timezone: data.timezone?.id,
        accuracy: Number.isFinite(data.accuracy_radius) ? `${data.accuracy_radius} km` : null,
        currency: data.currency?.code
    };
    for (const [field, value] of Object.entries(values)) {
        document.querySelector(`#result-${field}`).textContent = value || "Not available";
    }
    document.querySelector("#json").textContent = JSON.stringify(data, null, 2);
    result.hidden = false;
}

async function lookup(ip) {
    result.hidden = true;
    if (ip && !isIp(ip)) {
        showStatus("Enter a valid IPv4 or IPv6 address.", true);
        input.focus();
        return;
    }
    const endpoint = new URL(form.dataset.api, location.origin);
    if (endpoint.origin !== location.origin) {
        showStatus("The lookup endpoint must be on this site.", true);
        return;
    }
    if (ip) endpoint.pathname = `${endpoint.pathname.replace(/\/$/, "")}/${encodeURIComponent(ip)}`;
    buttons.forEach(button => { button.disabled = true; });
    showStatus("Looking up the address…");
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 10000);
    try {
        const response = await fetch(endpoint, {
            cache: "no-store", redirect: "error", signal: controller.signal
        });
        const data = response.headers.get("content-type")?.includes("application/json")
            ? await response.json() : null;
        if (!response.ok || data?.success !== true) {
            const message = typeof data?.message === "string" && data.message;
            showStatus(message || `Lookup unavailable (HTTP ${response.status}).`, true);
            return;
        }
        showResult(data);
        showStatus(`Lookup complete for ${data.ip}.`);
    } catch (error) {
        showStatus(error.name === "AbortError" ? "The lookup timed out." : "Could not load the lookup. Try again.", true);
    } finally {
        clearTimeout(timeout);
        buttons.forEach(button => { button.disabled = false; });
    }
}

form.addEventListener("submit", event => {
    event.preventDefault();
    lookup(input.value.trim());
});
myIp.addEventListener("click", () => {
    input.value = "";
    lookup("");
});
