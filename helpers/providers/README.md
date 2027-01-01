# wgopilot Provider Adapter Specification

This directory contains provider-specific API and integration plug-in modules.
Each provider module is a standalone executable POSIX `/bin/sh` (BusyBox `ash`) script (`<provider>.sh`) that sources `helpers/lib/provider_common.sh` and delegates CLI dispatch to `provider_dispatch "$@"`.

Core WGOPilot™ scripts (`common.sh`, `autopilot.sh`, `standby_manager.sh`, `leak_test.sh`, `benchmark.sh`, `build_cache.sh`, `lookup_city.sh`, `settings_manager.sh`, `settings_api.sh`, `maintenance_api.sh`, and `rpcd`) query capabilities and metadata dynamically through this adapter contract rather than hardcoding provider IDs.

---

## Module Contract

Every provider adapter MUST implement the core data/API functions and invoke `provider_dispatch "$@"` at the end of the file. `provider_common.sh` supplies clean defaults for all capability, label, and metadata commands so adapters only declare what differs.

### A. Relay, Server & Credential Commands

1. **`get_countries`** -> calls `api_get_countries_json`
   * **Output**: JSON array of countries and cities supported by the provider (`[{"id":...,"name":"...","code":"US","cities":[{"id":"...","name":"...","dns_name":"..."}]}]`).
   * **Usage**: Called by `helpers/build_cache.sh` to generate the interactive country/city catalog.

2. **`get_recommended [filter_key] [filter_val] [limit] [group] [country_code]`** -> calls `api_get_recommended`
   * **Arguments**: `country_id`, `city_id`, or `hostname` (optional), filter value, limit (default `1`), server group (default `standard`), optional 2-letter ISO `country_code` hint.
   * **Output**: Key-value records separated by `---`:
     ```text
     HOSTNAME=<hostname>
     IP=<ip_address>
     PORT=51820
     PUBKEY=<base64_public_key>
     LOAD=<integer_0_to_100>
     CITY=<city_name>
     COUNTRY_CODE=<2_letter_iso>
     ---
     ```

3. **`get_servers <country_id> <city_dns_or_id> [group]`** -> calls `api_get_servers_by_city`
   * **Output**: Pipe-delimited server entries sorted by load (one per line):
     ```text
     <hostname>|<ip_address>|<load_percent>|<public_key>
     ```

4. **`get_server_by_id <server_id>`** -> calls `api_get_server_by_id`
   * **Output**: Same key-value record format as `get_recommended`.

5. **`get_server_load <target>`** -> calls `api_get_server_load` (default: `0`)
   * **Output**: Integer `0`–`100` representing current load percentage.

6. **`get_city_pool <country_id> <city_dns> <country_code>`** -> calls `api_get_city_pool` (default fallback: `api_get_recommended "city_id" ...`)
   * **Output**: Same key-value record format as `get_recommended` for regional pool / gateway selection.

7. **`fetch_credentials [token_or_user] [pass]`** (alias: `fetch_private_key`) -> calls `api_fetch_credentials`
   * **Security**: Prefer passing secrets via `WGOPILOT_SECRET_PAYLOAD` rather than command-line arguments.
   * **Output**: Extracted/registered WireGuard® private key, or portal setup instructions if token auto-fetch is unsupported.

8. **`fetch_auth_token [user] [pass]`** *(Optional)* -> calls `api_fetch_auth_token` if defined
   * **Output**: Short-lived provider auth token (for providers requiring dynamic auth tokens, e.g. port forwarding).

9. **`register_server_key <server_ip> <token> <pubkey>`** *(Optional)* -> calls `api_register_server_key` if defined
   * **Usage**: Required only when `needs_key_registration` returns `1` (e.g. PIA `addKey` endpoint registration).

10. **`get_time_sync`** -> calls `api_get_time_sync` (default: `date`)
    * **Output**: HTTP `Date:` header timestamp for boot-time clock calibration.

---

### B. Defaults, Capabilities & Metadata Commands

All commands below are handled directly by `provider_dispatch` in `helpers/lib/provider_common.sh` using `PROVIDER_*` variables (with backward-compatible defaults):

| Command | Variable / Function | Default | Description |
| :--- | :--- | :--- | :--- |
| `get_provider_name` | `PROVIDER_DISPLAY_NAME` | `"Provider"` | Human-readable provider name |
| `get_supported_groups` | `api_get_supported_groups()` | `standard\|Standard` | Newline-separated `key\|Label` list of groups |
| `get_group_label <group>` | `api_get_group_label "$2"` | Standard map (`double`->"Double VPN", `p2p`->"P2P", `onion`->"Onion Over VPN", `dedicated`->"Dedicated IP", `static`->"Static IP", `streaming`->"Streaming", `port_forward`->"Port Forwarding", `*`->"Standard") | Provider-specific display label for a normalized group key (e.g. `MultiHop`, `Secure Core`) |
| `get_default_dns` | `api_get_default_dns()` | `""` | Space-separated private VPN DNS IP(s) |
| `get_default_port` | `api_get_default_port()` | `51820` | Default WireGuard® UDP port |
| `get_default_client_ip` | `api_get_default_client_ip()` | `""` | Default interface IPv4 CIDR |
| `get_default_client_ipv6` | `api_get_default_client_ipv6()` | `""` | Default interface IPv6 CIDR (or empty) |
| `supports_tokens` | `PROVIDER_SUPPORTS_TOKENS` | `0` | `1` if API token/account auto-key fetch is supported |
| `supports_pools` | `PROVIDER_SUPPORTS_POOLS` | `0` | `1` if regional city pool gateways are supported |
| `supports_port_forwarding` | `PROVIDER_SUPPORTS_PF` | `0` | `1` if port forwarding is supported |
| `supports_openvpn` | `PROVIDER_SUPPORTS_OPENVPN` | `1` | `1` if OpenVPN® is supported; `0` for WireGuard®-only providers |
| `needs_key_registration` | `PROVIDER_NEEDS_KEY_REG` | `0` | `1` if server-side key registration (`register_server_key`) is needed |
| `get_domain_pattern` | `PROVIDER_DOMAIN_PATTERN` | `""` | Pipe-separated shell glob pattern(s) matching provider server FQDNs |
| `get_pool_domain_pattern` | `PROVIDER_POOL_DOMAIN_PATTERN` | `""` | Pipe-separated shell glob pattern(s) matching regional pool domains |
| `get_probe_host` | `PROVIDER_PROBE_HOST` | `""` | Representative server hostname for latency/API probes |
| `get_country_arg_type` | `PROVIDER_COUNTRY_ARG_TYPE` | `"iso"` | `"id"` (numeric country IDs) or `"iso"` (2-letter ISO codes) for `get_servers` |
| `get_extra_known_dns` | `PROVIDER_EXTRA_KNOWN_DNS` | `""` | Space-separated extra trusted provider DNS IPs (e.g. ad-block/custom resolvers) |
| `get_deal_slug` | `PROVIDER_DEAL_SLUG` | Lowercase script basename (without `.sh`) | Slug for `https://popeye-d-sailor.github.io/go/<slug>` (`""` disables deal link) |
| `get_isp_dns_pattern` | `PROVIDER_ISP_DNS_PATTERN` | `PROVIDER_DISPLAY_NAME` | Case-insensitive regex (`|`-separated) of trusted ISP/ORG names for DNS leak checks |
| `get_cache_prefix` | `PROVIDER_CACHE_PREFIX` | `<id>_` | Prefix used for `/tmp/wgopilot_cache/<prefix>*` files |
| `get_metadata_json` | *(aggregated)* | Valid 1-line JSON | Returns complete provider capability JSON object (see schema below) |

#### `get_metadata_json` Schema (1-line JSON)

```json
{"id":"nordvpn","display_name":"NordVPN","supports_tokens":true,"supports_pools":true,"supports_port_forwarding":false,"supports_openvpn":true,"needs_key_registration":false,"default_port":51820,"default_dns":"103.86.96.100 103.86.99.100","deal_slug":"nord","cache_prefix":"nord_","country_arg_type":"id","supported_groups":[{"key":"standard","label":"Standard"}]}
```

---

## How to Add a New Provider in 2 Files

WGOPilot™ is designed so adding a new native VPN provider requires touching **only 2 files** (zero edits to core routing, firewall, CLI menu, or `rpcd` engine scripts):

### File 1: POSIX `/bin/sh` Provider Adapter (`helpers/providers/<id>.sh`)

Create `helpers/providers/<id>.sh` with LF (`\n`) line endings and `0755` permissions:

```sh
#!/bin/sh
HELPERS_DIR=$(cd "$(dirname "$0")/.." && pwd)
FETCH_HELPER="${HELPERS_DIR}/fetch_api.sh"
[ -f "${HELPERS_DIR}/lib/provider_common.sh" ] && . "${HELPERS_DIR}/lib/provider_common.sh"

# Implement required API functions:
api_get_countries_json() { ... }
api_get_recommended() { ... }
api_get_servers_by_city() { ... }
api_get_server_by_id() { ... }
api_get_default_dns() { echo "10.x.x.1"; }
api_get_default_port() { echo "51820"; }
api_get_default_client_ip() { echo "10.x.x.2/32"; }
api_get_supported_groups() {
    echo "standard|Standard"
}

# Optional: override only if your provider names groups differently
# api_get_group_label() {
#     case "$1" in
#         double|double_vpn|multihop) printf '%s\n' "MultiHop" ;;
#     esac
# }

# Declare provider metadata (omit anything matching provider_common.sh defaults)
PROVIDER_DISPLAY_NAME="ExampleVPN"
PROVIDER_SUPPORTS_TOKENS=0
PROVIDER_SUPPORTS_POOLS=0
PROVIDER_SUPPORTS_PF=0
PROVIDER_SUPPORTS_OPENVPN=1
PROVIDER_DOMAIN_PATTERN="*.examplevpn.net"
PROVIDER_PROBE_HOST="us-east.examplevpn.net"
PROVIDER_COUNTRY_ARG_TYPE="iso"

provider_dispatch "$@"
```

### File 2: Declarative Web Cockpit Catalog (`web/js/catalogs.js`)

Register the provider's UI brand metadata, icon, protocol summary, and comparison card details in `PROVIDER_BRAND_CATALOG` and `BUILTIN_PROVIDER_CAPABILITIES` inside `web/js/catalogs.js`.

### Pre-Flight Verification Checklist

1. Syntax & POSIX check: `sh -n helpers/providers/<id>.sh` and `shellcheck helpers/providers/<id>.sh` (must use LF line endings, no Bashisms).
2. Metadata contract check:
   * `sh helpers/providers/<id>.sh get_metadata_json` outputs valid single-line JSON.
   * `sh helpers/providers/<id>.sh supports_pools`, `supports_openvpn`, `get_cache_prefix`, `get_group_label double`, `get_country_arg_type` return expected values.
3. Done! Provider discovery, caching, Autopilot, Warm Standby, leak checks, CLI menus, and API endpoints pick up `<id>` automatically.
