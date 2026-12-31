# Caddy

Caddy is our reverse proxy, handling incoming requests and routing them to the appropriate services in our homelab.

## Installation

- Create a small VM in Proxmox
- Install a lightweight Linux distribution (e.g., Debian)
- Install Caddy
  - Follow the official [Caddy documentation](https://caddyserver.com/docs/install) for installation instructions.

## Configuration

This example uses the reserved network `192.0.2.0/24` for the LAN. Replace
both occurrences with the subnet Caddy sees for direct LAN clients. Check the
connection source before using this policy behind another proxy. Give the
Caddy service user write access to `/var/log/caddy` before validation.

```caddyfile
{
    admin 127.0.0.1:2019
}

(edge_access) {
    log {
        output file /var/log/caddy/edge-access.json {
            mode 0600
            roll_at 00:00
            roll_size 10MiB
            roll_keep 14
            roll_keep_for 168h
        }
        format filter {
            wrap json
            request>headers delete
            resp_headers delete
            request>uri regexp "[?].*$" ""
        }
    }
}

(private_access) {
    import edge_access
    @lan remote_ip 192.0.2.0/24
    log_skip @lan
}

app.home.arpa {
    import private_access
    @outside not remote_ip 192.0.2.0/24
    respond @outside "Forbidden" 403
    reverse_proxy http://192.0.2.10
    tls /etc/caddy/certs/app.home.arpa.pem /etc/caddy/certs/app.home.arpa-key.pem
}

docs.example.com {
    import edge_access
    reverse_proxy http://192.0.2.10
    tls admin@example.com
}
```

The private site's `respond` rule denies requests from outside the LAN.
`log_skip` only controls logging. The public site logs all requests. On the
private site, only requests from outside the LAN enter this access log.
Headers and query strings are removed. Client addresses and paths remain
sensitive. Rotation runs at midnight or 10 MiB, with up to 14 archives
and a seven-day age limit checked at rotation.

Application traffic enters through Caddy. Kubernetes hostnames are proxied to the Gateway API data-plane address; the matching `HTTPRoute` selects the application Service. Caddy must preserve the original request hostname so that the Gateway can match the correct route.

## Certs

For local certs, we use [MKCert](https://github.com/FiloSottile/mkcert) to create self-signed certificates for endpoints not available outside of LAN. These certs are trusted by the local machine and remove any browser warnings about untrusted certificates.

For public certs, Caddy automatically obtains and renews SSL/TLS certificates for your domains using [Let's Encrypt](https://letsencrypt.org). Simply adding the tls example@example.com directive to the Caddyfile enables this functionality.

Public certificate issuance depends on public DNS resolving to the current WAN interface address and the required NAT/firewall path reaching Caddy. If renewal fails, compare the authoritative public DNS answer with the firewall's assigned WAN address before changing Caddy or port-forwarding rules.

After correcting DNS, restart or reload Caddy as appropriate, then verify that it obtained a fresh certificate and that an external client can validate the complete TLS chain. Do not commit Caddy's ACME account data, certificate private keys, or storage backups.
