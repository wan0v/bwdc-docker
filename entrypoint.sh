#!/bin/sh
set -eu

DATA_DIR="${BITWARDENCLI_CONNECTOR_APPDATA_DIR:-/data}"
DATA_FILE="$DATA_DIR/data.json"

mkdir -p "$DATA_DIR"

fail() {
  echo "FEHLER: $1" >&2
  exit 1
}

: "${BW_CLIENTID:?BW_CLIENTID muss gesetzt sein (organization.<guid>)}"
: "${BW_CLIENTSECRET:?BW_CLIENTSECRET muss gesetzt sein}"
: "${LDAP_HOSTNAME:?LDAP_HOSTNAME muss gesetzt sein}"
: "${LDAP_ROOTPATH:?LDAP_ROOTPATH (Base-DN) muss gesetzt sein}"
: "${LDAP_USERNAME:?LDAP_USERNAME (Bind-DN) muss gesetzt sein}"
: "${LDAP_PASSWORD:?LDAP_PASSWORD (Bind-Passwort) muss gesetzt sein}"
: "${SYNC_USER_FILTER:?SYNC_USER_FILTER muss gesetzt sein}"

# 1) Optional: eigenen (selfhosted) Bitwarden/Vaultwarden-Server hinterlegen
if [ -n "${BW_SERVER:-}" ]; then
  bwdc config server "$BW_SERVER"
fi

# 2) Login. bwdc liest BW_CLIENTID / BW_CLIENTSECRET automatisch aus der Umgebung.
bwdc login

[ -f "$DATA_FILE" ] || echo '{}' > "$DATA_FILE"

# 3) Directory-Typ auf LDAP stellen (0 = "Active Directory / Any other
#    LDAP-based directory"; LDAP_AD=true schaltet innerhalb dieses Typs auf
#    AD-spezifisches Verhalten um).
bwdc config directory 0

# 4) directoryConfig_0 + syncConfig aus den Env-Variablen zusammenbauen.
#    Ein vorhandenes "password"-Feld (falls schon von bwdc gesetzt) wird
#    beibehalten, das eigentliche Setzen passiert unten via `bwdc config`.
tmp_file="$(mktemp)"
jq \
  --argjson ssl "$( [ "${LDAP_SSL:-true}" = "true" ] && echo true || echo false )" \
  --argjson sslAllowUnauthorized "$( [ "${LDAP_SSL_ALLOW_UNAUTHORIZED:-false}" = "true" ] && echo true || echo false )" \
  --arg port "${LDAP_PORT:-636}" \
  --argjson currentUser false \
  --argjson ad "$( [ "${LDAP_AD:-false}" = "true" ] && echo true || echo false )" \
  --arg hostname "$LDAP_HOSTNAME" \
  --arg rootPath "$LDAP_ROOTPATH" \
  --arg username "$LDAP_USERNAME" \
  --arg sslCaPath "${LDAP_SSL_CA_PATH:-}" \
  --argjson users "$( [ "${SYNC_USERS:-true}" = "true" ] && echo true || echo false )" \
  --argjson groups "$( [ "${SYNC_GROUPS:-false}" = "true" ] && echo true || echo false )" \
  --argjson interval "${SYNC_INTERVAL_MINUTES:-60}" \
  --argjson removeDisabled "$( [ "${SYNC_REMOVE_DISABLED:-false}" = "true" ] && echo true || echo false )" \
  --argjson overwriteExisting "$( [ "${SYNC_OVERWRITE_EXISTING:-false}" = "true" ] && echo true || echo false )" \
  --argjson useEmailPrefixSuffix "$( [ "${SYNC_USE_EMAIL_PREFIX_SUFFIX:-false}" = "true" ] && echo true || echo false )" \
  --arg creationDateAttribute "${SYNC_CREATION_DATE_ATTRIBUTE:-createTimestamp}" \
  --arg revisionDateAttribute "${SYNC_REVISION_DATE_ATTRIBUTE:-modifyTimestamp}" \
  --arg emailPrefixAttribute "${SYNC_EMAIL_PREFIX_ATTRIBUTE:-uid}" \
  --arg memberAttribute "${SYNC_MEMBER_ATTRIBUTE:-member}" \
  --arg userObjectClass "${SYNC_USER_OBJECTCLASS:-inetOrgPerson}" \
  --arg groupObjectClass "${SYNC_GROUP_OBJECTCLASS:-groupOfNames}" \
  --arg userEmailAttribute "${SYNC_USER_EMAIL_ATTRIBUTE:-mail}" \
  --arg groupNameAttribute "${SYNC_GROUP_NAME_ATTRIBUTE:-cn}" \
  --arg userFilter "$SYNC_USER_FILTER" \
  --arg groupFilter "${SYNC_GROUP_FILTER:-}" \
  --arg groupPath "${SYNC_GROUP_PATH:-}" \
  --arg userPath "${SYNC_USER_PATH:-}" \
  '
  .directoryConfig_0 = (
    (.directoryConfig_0 // {}) as $existing |
    {
      ssl: $ssl,
      sslAllowUnauthorized: $sslAllowUnauthorized,
      port: $port,
      currentUser: $currentUser,
      ad: $ad,
      hostname: $hostname,
      rootPath: $rootPath,
      username: $username,
      sslCaPath: $sslCaPath
    }
    + (if $existing.password then {password: $existing.password} else {} end)
  )
  |
  .syncConfig = {
    users: $users,
    groups: $groups,
    interval: $interval,
    removeDisabled: $removeDisabled,
    overwriteExisting: $overwriteExisting,
    useEmailPrefixSuffix: $useEmailPrefixSuffix,
    creationDateAttribute: $creationDateAttribute,
    revisionDateAttribute: $revisionDateAttribute,
    emailPrefixAttribute: $emailPrefixAttribute,
    memberAttribute: $memberAttribute,
    userObjectClass: $userObjectClass,
    groupObjectClass: $groupObjectClass,
    userEmailAttribute: $userEmailAttribute,
    groupNameAttribute: $groupNameAttribute,
    userFilter: $userFilter,
    groupFilter: $groupFilter,
    groupPath: $groupPath,
    userPath: $userPath
  }
  ' "$DATA_FILE" > "$tmp_file"
mv "$tmp_file" "$DATA_FILE"

# 5) Bind-Passwort setzen. --secretenv liest den Wert direkt aus der
#    genannten Umgebungsvariable, ohne ihn als Klartext-Argument zu übergeben.
bwdc config ldap.password --secretenv LDAP_PASSWORD

echo "=== bwdc Konfiguration ==="
echo "Server:      ${BW_SERVER:-<default: bitwarden.com>}"
echo "LDAP Host:   ${LDAP_HOSTNAME}:${LDAP_PORT:-636} (ssl=${LDAP_SSL:-true}, ad=${LDAP_AD:-false})"
echo "Base DN:     ${LDAP_ROOTPATH}"
echo "User-Filter: ${SYNC_USER_FILTER}"
echo "=========================="

echo "Führe initialen Test-Sync aus (bwdc test)..."
bwdc test --pretty || echo "Test-Sync fehlgeschlagen - bitte Konfiguration prüfen."

INTERVAL_MINUTES="${SYNC_INTERVAL_MINUTES:-60}"
echo "Starte Sync-Schleife, Intervall: ${INTERVAL_MINUTES} Minuten."

while true; do
  echo "$(date -Iseconds) - bwdc sync wird ausgeführt"
  if ! bwdc sync --pretty; then
    echo "$(date -Iseconds) - sync fehlgeschlagen, naechster Versuch in ${INTERVAL_MINUTES} Minuten"
  fi
  sleep "$((INTERVAL_MINUTES * 60))"
done
