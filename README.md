# bwdc-cli in Docker (LDAP Sync, purely env-var driven)

## Setup
```bash
cp .env.example .env
# fill .env with real values
docker compose up -d --build
docker compose logs -f
```
The container:
1. logs in on startup with `BW_CLIENTID` / `BW_CLIENTSECRET`,
2. builds the internal `data.json` entirely from the env variables (LDAP connection, attributes, user/group filters),
3. sets the LDAP bind password securely via `bwdc config ldap.password --secretenv`,
4. runs `bwdc test` once (shows in the logs who would be synced),
5. then runs permanently in a loop, executing a real `bwdc sync` every `SYNC_INTERVAL_MINUTES`.

## The user filter
`SYNC_USER_FILTER` is a normal LDAP filter expression. Examples:
```
# Only members of a specific group
(&(objectClass=inetOrgPerson)(memberOf=cn=bitwarden-users,ou=groups,dc=example,dc=com))
# Only active employees (no deactivation flag set)
(&(objectClass=inetOrgPerson)(!(employeeStatus=inactive)))
```
**Important:** Without a filter, bwdc tries to sync *all* LDAP users. If that exceeds your Bitwarden seat limit, the sync fails without a meaningful error message.

## Important limitations (please read before production use)
- **No official Docker image**: Bitwarden itself does not maintain a container for `bwdc` (that was an explicit decision in the project). This setup downloads the official Linux release binary and wraps it.
- **Secrets are stored in plaintext in the volume**: Without an OS keychain (not available in the container), `bwdc` stores passwords/tokens in plaintext in `/data/data.json` (`BITWARDENCLI_CONNECTOR_PLAINTEXT_SECRETS=true`). Secure the Docker volume accordingly (filesystem permissions, backup encryption, don't share secrets in log output).
- **`directory 0` = LDAP/AD**: The index for the directory type (0 = "Active Directory / any other generic LDAP directory", the `LDAP_AD` flag then distinguishes between AD and generic LDAP) is based on reverse-engineered community sources (GitHub issues) and the `bwdc` source code, not on official documentation for this exact value. After the first start, be sure to check with `docker compose exec bwdc bwdc test --pretty` whether the expected users/groups come back.
- **No built-in sync loop in bwdc itself**: The CLI only knows a one-time `bwdc sync`. The interval handling (`SYNC_INTERVAL_MINUTES`) is handled by the `entrypoint.sh` script via a `sleep` loop, not by bwdc itself.
- **Version status**: `BWDC_VERSION` in the `compose.yml` build arg currently points to `2026.4.0`. New releases: https://github.com/bitwarden/directory-connector/releases – field names in `data.json` may change between major version jumps.

## All available env variables
See `.env.example` – every variable set there is wired into `compose.yml`, so no file needs to be manually edited inside the container after initial setup.
