#!/usr/bin/env bash
# ============================================================================
# setup.sh — Prepara todo lo necesario para ejecutar Proyecto-DW
#
# Instala y verifica:
#   · Git, curl, unzip
#   · JDK 17+ y Maven
#   · PostgreSQL 17 (base "sistema" con esquema, funciones y datos de prueba)
#   · VS Code y las extensiones recomendadas del proyecto
#   · Dependencias de Maven (para que luego funcione ./start.sh en modo offline)
#   · Archivo .env para el correo de recuperación (opcional)
#
# Uso:
#   ./setup.sh                 Prepara todo (pregunta antes de cambiar el sistema)
#   ./setup.sh --check         Solo diagnóstico: muestra qué falta y no cambia nada
#   ./setup.sh --db-only       Solo prepara/verifica la base de datos
#   ./setup.sh --reset-db      Recrea la base y vuelve a cargar los datos de prueba
#   ./setup.sh -y              No pregunta (acepta todo)
#
# Variables opcionales:
#   DB_NAME=sistema DB_USER=postgres DB_PASSWORD=admin123
#   DB_HOST=localhost DB_PORT=5432
#
# Requisitos del script: Linux basado en Debian/Ubuntu (Linux Mint incluido).
# ============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DB_NAME="${DB_NAME:-sistema}"
DB_USER="${DB_USER:-postgres}"
DB_PASSWORD="${DB_PASSWORD:-admin123}"
DB_HOST="${DB_HOST:-localhost}"
DB_PORT="${DB_PORT:-5432}"

CHECK_ONLY=0
ASSUME_YES=0
RESET_DB=0
SKIP_SYSTEM=0
SKIP_DB=0
SKIP_EXT=0
SKIP_BUILD=0

usage() {
  cat <<'EOF'
Prepara todo lo necesario para ejecutar Proyecto-DW.

Uso:
  ./setup.sh                 Prepara todo (pregunta antes de cambiar el sistema)
  ./setup.sh --check         Solo diagnóstico: muestra qué falta y no cambia nada
  ./setup.sh --db-only       Solo prepara/verifica la base de datos
  ./setup.sh --reset-db      Recrea la base y vuelve a cargar los datos de prueba
  ./setup.sh -y              No pregunta (acepta todo)

Opciones:
  --skip-system              No instala paquetes del sistema
  --skip-db                  No toca la base de datos
  --skip-ext                 No instala extensiones de VS Code
  --skip-build               No descarga dependencias ni compila el backend
  -h, --help                 Muestra esta ayuda

Variables opcionales:
  DB_NAME=sistema DB_USER=postgres DB_PASSWORD=admin123
  DB_HOST=localhost DB_PORT=5432

Requisitos: Linux basado en Debian/Ubuntu (Linux Mint incluido).
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --check)       CHECK_ONLY=1 ;;
    --reset-db)    RESET_DB=1 ;;
    --db-only)     SKIP_SYSTEM=1; SKIP_EXT=1; SKIP_BUILD=1 ;;
    --skip-system) SKIP_SYSTEM=1 ;;
    --skip-db)     SKIP_DB=1 ;;
    --skip-ext)    SKIP_EXT=1 ;;
    --skip-build)  SKIP_BUILD=1 ;;
    -y|--yes)      ASSUME_YES=1 ;;
    -h|--help)     usage; exit 0 ;;
    *) echo "Opción no reconocida: $1" >&2; echo; usage; exit 2 ;;
  esac
  shift
done

# ---------------------------------------------------------------------------
# Utilidades de salida
# ---------------------------------------------------------------------------
if [[ -t 1 ]]; then
  BLUE=$'\033[1;34m'; GREEN=$'\033[1;32m'; YELLOW=$'\033[1;33m'
  RED=$'\033[1;31m'; RESET=$'\033[0m'
else
  BLUE=""; GREEN=""; YELLOW=""; RED=""; RESET=""
fi

log()  { printf '%s==>%s %s\n' "$BLUE" "$RESET" "$*"; }
ok()   { printf '%s  ✓%s %s\n' "$GREEN" "$RESET" "$*"; }
warn() { printf '%s  !%s %s\n' "$YELLOW" "$RESET" "$*" >&2; }
die()  { printf '%s  ✗%s %s\n' "$RED" "$RESET" "$*" >&2; exit 1; }

confirm() {
  (( ASSUME_YES )) && return 0
  local answer=""
  read -r -p "$(printf '%s?%s %s [s/N] ' "$YELLOW" "$RESET" "$1")" answer || true
  [[ "$answer" =~ ^[sSyY]$ ]]
}

[[ "$DB_NAME" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] ||
  die "DB_NAME inválido: usa solo letras, números y guion bajo."
[[ "$DB_USER" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] ||
  die "DB_USER inválido: usa solo letras, números y guion bajo."

DB_PASSWORD_SQL="${DB_PASSWORD//\'/\'\'}"

as_root() {
  if [[ $EUID -eq 0 ]]; then
    "$@"
  else
    sudo "$@"
  fi
}

as_postgres() {
  if [[ $EUID -eq 0 ]]; then
    runuser -u postgres -- "$@"
  else
    sudo -u postgres -- "$@"
  fi
}

is_local_db() {
  [[ "$DB_HOST" == "localhost" || "$DB_HOST" == "127.0.0.1" || "$DB_HOST" == "::1" ]]
}

# ---------------------------------------------------------------------------
# Detección del sistema
# ---------------------------------------------------------------------------
if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  . /etc/os-release
else
  ID=""; ID_LIKE=""; VERSION_CODENAME=""; UBUNTU_CODENAME=""
fi

if [[ " ${ID:-} ${ID_LIKE:-} " != *debian* && " ${ID:-} ${ID_LIKE:-} " != *ubuntu* ]]; then
  die "Este script está pensado para Debian/Ubuntu/Linux Mint. Instala manualmente: JDK 17+, Maven, PostgreSQL 17 y VS Code."
fi

# ---------------------------------------------------------------------------
# Diagnóstico de herramientas
# ---------------------------------------------------------------------------
java_major() {
  command -v java >/dev/null 2>&1 || { echo 0; return; }
  java -version 2>&1 | head -n 1 | grep -oE '"[0-9]+' | tr -d '"' | head -n 1
}

JAVA_MAJOR="$(java_major)"
PG_MAJOR="$(command -v psql >/dev/null 2>&1 && psql --version | grep -oE '[0-9]+' | head -n 1 || echo 0)"

print_tool() { printf '  %-28s %s\n' "$1" "$2"; }

log "Diagnóstico del entorno"
print_tool "Git" "$(command -v git >/dev/null 2>&1 && git --version || echo 'FALTA')"
print_tool "curl" "$(command -v curl >/dev/null 2>&1 && curl --version | head -n1 || echo 'FALTA')"
print_tool "Java (JDK 17+)" "$([[ "$JAVA_MAJOR" =~ ^[0-9]+$ ]] && (( JAVA_MAJOR >= 17 )) && echo "ok (Java $JAVA_MAJOR)" || echo 'FALTA o versión < 17')"
print_tool "Maven 3.8+" "$(command -v mvn >/dev/null 2>&1 && mvn -v 2>/dev/null | head -n1 || echo 'FALTA')"
print_tool "PostgreSQL" "$(command -v psql >/dev/null 2>&1 && psql --version || echo 'FALTA')"
print_tool "VS Code" "$(command -v code >/dev/null 2>&1 && code --version 2>/dev/null | head -n1 || echo 'FALTA')"
print_tool "Archivo .env" "$([[ -f "$ROOT/.env" ]] && echo 'ok' || echo 'no existe (opcional)')"

# Extensiones recomendadas (se usan también en .vscode/extensions.json)
VSCODE_EXTENSIONS=(
  "vscjava.vscode-java-pack"
  "vmware.vscode-boot-dev-pack"
  "ms-ossdata.vscode-pgsql"
  "esbenp.prettier-vscode"
  "ritwickdey.liveserver"
  "ms-vscode.live-server"
)

INSTALLED_EXT=""
if command -v code >/dev/null 2>&1; then
  INSTALLED_EXT="$(code --list-extensions 2>/dev/null || true)"
fi

if command -v code >/dev/null 2>&1; then
  MISSING_EXT=()
  for ext in "${VSCODE_EXTENSIONS[@]}"; do
    grep -qx "$ext" <<<"$INSTALLED_EXT" || MISSING_EXT+=("$ext")
  done
  if ((${#MISSING_EXT[@]})); then
    print_tool "Extensiones VS Code" "faltan ${#MISSING_EXT[@]} de ${#VSCODE_EXTENSIONS[@]}"
  else
    print_tool "Extensiones VS Code" "ok (${#VSCODE_EXTENSIONS[@]} instaladas)"
  fi
fi

# Estado de la base de datos
DB_REACHABLE=0
DB_EXISTS=0
DB_SCHEMA=0
if command -v psql >/dev/null 2>&1; then
  if PGPASSWORD="$DB_PASSWORD" psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d postgres -tAc 'SELECT 1' >/dev/null 2>&1; then
    DB_REACHABLE=1
    if PGPASSWORD="$DB_PASSWORD" psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d postgres -tAc \
        "SELECT 1 FROM pg_database WHERE datname = '$DB_NAME'" 2>/dev/null | grep -q 1; then
      DB_EXISTS=1
      if PGPASSWORD="$DB_PASSWORD" psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -tAc \
          "SELECT to_regclass('public.\"Hospital\"') IS NOT NULL" 2>/dev/null | grep -q t; then
        DB_SCHEMA=1
      fi
    fi
  fi
fi
print_tool "Base '$DB_NAME'" "$([[ $DB_REACHABLE -eq 1 ]] && echo 'servidor accesible' || echo 'sin conexión')"
print_tool "Esquema cargado" "$([[ $DB_SCHEMA -eq 1 ]] && echo 'ok' || echo 'no')"

if (( CHECK_ONLY )); then
  echo
  MISSING=0
  [[ "$JAVA_MAJOR" =~ ^[0-9]+$ ]] && (( JAVA_MAJOR >= 17 )) || { warn "Falta JDK 17+"; MISSING=1; }
  command -v mvn  >/dev/null 2>&1 || { warn "Falta Maven"; MISSING=1; }
  command -v psql >/dev/null 2>&1 || { warn "Falta PostgreSQL"; MISSING=1; }
  command -v code >/dev/null 2>&1 || { warn "Falta VS Code"; MISSING=1; }
  if command -v code >/dev/null 2>&1 && ((${#MISSING_EXT[@]})); then
    warn "Faltan ${#MISSING_EXT[@]} extensión(es) de VS Code"
    MISSING=1
  fi
  (( DB_SCHEMA )) || { warn "La base '$DB_NAME' no tiene el esquema cargado"; MISSING=1; }
  if (( MISSING )); then
    echo
    warn "Ejecuta ./setup.sh para instalar y preparar lo que falta."
    exit 1
  fi
  echo
  ok "Todo listo. Arranca con ./start.sh"
  exit 0
fi

# ---------------------------------------------------------------------------
# 1. Paquetes del sistema
# ---------------------------------------------------------------------------
install_pgdg() {
  log "Configurando el repositorio oficial de PostgreSQL (PGDG)"
  as_root apt-get update -y
  as_root apt-get install -y curl ca-certificates gnupg lsb-release

  as_root install -d -m 0755 /usr/share/postgresql-common/pgdg
  curl -fsSL https://www.postgresql.org/media/keys/ACCC4CF8.asc |
    as_root gpg --dearmor --yes -o /usr/share/postgresql-common/pgdg/apt.postgresql.org.gpg

  local codename="${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"
  [[ -n "$codename" ]] || die "No se pudo determinar la versión de Ubuntu para el repositorio de PostgreSQL."

  echo "deb [signed-by=/usr/share/postgresql-common/pgdg/apt.postgresql.org.gpg] https://apt.postgresql.org/pub/repos/apt ${codename}-pgdg main" |
    as_root tee /etc/apt/sources.list.d/pgdg.list >/dev/null

  as_root apt-get update -y
  as_root apt-get install -y postgresql-17 postgresql-contrib-17
}

install_vscode() {
  log "Instalando VS Code desde el repositorio oficial de Microsoft"
  as_root apt-get install -y wget gpg apt-transport-https
  as_root install -d -m 0755 /etc/apt/keyrings

  curl -fsSL https://packages.microsoft.com/keys/microsoft.asc |
    as_root gpg --dearmor --yes -o /etc/apt/keyrings/microsoft.gpg

  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/microsoft.gpg] https://packages.microsoft.com/repos/code stable main" |
    as_root tee /etc/apt/sources.list.d/vscode.list >/dev/null

  as_root apt-get update -y
  as_root apt-get install -y code
}

install_system() {
  (( SKIP_SYSTEM )) && return 0

  local packages=()

  command -v git  >/dev/null 2>&1 || packages+=(git)
  command -v curl >/dev/null 2>&1 || packages+=(curl)
  command -v unzip >/dev/null 2>&1 || packages+=(unzip)
  command -v mvn  >/dev/null 2>&1 || packages+=(maven)
  [[ "$JAVA_MAJOR" =~ ^[0-9]+$ ]] && (( JAVA_MAJOR >= 17 )) || packages+=(openjdk-17-jdk)

  if ((${#packages[@]})); then
    log "Instalando paquetes: ${packages[*]}"
    as_root apt-get update -y
    as_root apt-get install -y "${packages[@]}"
  fi

  if ! command -v psql >/dev/null 2>&1; then
    install_pgdg
  elif (( PG_MAJOR > 0 && PG_MAJOR < 15 )); then
    warn "PostgreSQL $PG_MAJOR es antiguo. Se recomienda 17."
  fi

  if ! command -v code >/dev/null 2>&1; then
    if confirm "VS Code no está instalado. ¿Instalarlo desde el repositorio oficial?"; then
      install_vscode
    else
      warn "VS Code no se instalará. Instálalo manualmente desde https://code.visualstudio.com/"
    fi
  fi

  JAVA_MAJOR="$(java_major)"
  if ! [[ "$JAVA_MAJOR" =~ ^[0-9]+$ ]] || (( JAVA_MAJOR < 17 )); then
    warn "Java sigue por debajo de 17. Actívalo con: sudo update-alternatives --config java"
  fi
}

# ---------------------------------------------------------------------------
# 2. Extensiones de VS Code
# ---------------------------------------------------------------------------
install_extensions() {
  (( SKIP_EXT )) && return 0

  if ! command -v code >/dev/null 2>&1; then
    warn "VS Code no está disponible; se omiten las extensiones."
    return 0
  fi

  log "Instalando extensiones de VS Code"
  local installed
  installed="$(code --list-extensions 2>/dev/null || true)"
  for ext in "${VSCODE_EXTENSIONS[@]}"; do
    if grep -qx "$ext" <<<"$installed"; then
      ok "$ext"
    else
      if code --install-extension "$ext" --force >/dev/null 2>&1; then
        ok "$ext"
      else
        warn "No se pudo instalar $ext (puedes hacerlo desde VS Code → Extensiones)"
      fi
    fi
  done
}

# ---------------------------------------------------------------------------
# 3. Base de datos
# ---------------------------------------------------------------------------
ensure_postgres_running() {
  is_local_db || return 0
  command -v systemctl >/dev/null 2>&1 || return 0

  if ! pg_isready -h "$DB_HOST" -p "$DB_PORT" >/dev/null 2>&1; then
    log "Iniciando el servicio de PostgreSQL"
    as_root systemctl enable --now postgresql >/dev/null 2>&1 || true
  fi

  for _ in $(seq 1 15); do
    pg_isready -h "$DB_HOST" -p "$DB_PORT" >/dev/null 2>&1 && return 0
    sleep 1
  done
  die "PostgreSQL no responde en $DB_HOST:$DB_PORT."
}

db_connect_ok() {
  PGPASSWORD="$DB_PASSWORD" psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d postgres -tAc 'SELECT 1' >/dev/null 2>&1
}

db_exists() {
  PGPASSWORD="$DB_PASSWORD" psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d postgres -tAc \
    "SELECT 1 FROM pg_database WHERE datname = '$DB_NAME'" 2>/dev/null | grep -q 1
}

db_has_schema() {
  db_exists || return 1
  PGPASSWORD="$DB_PASSWORD" psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" -tAc \
    "SELECT to_regclass('public.\"Hospital\"') IS NOT NULL" 2>/dev/null | grep -q t
}

run_sql() {
  local file="$1"
  [[ -f "$file" ]] || die "No se encontró el script: $file"
  printf '   · %s\n' "${file#"$ROOT"/}"
  if ! PGPASSWORD="$DB_PASSWORD" PGOPTIONS='-c client_min_messages=warning' \
      psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" \
        -v ON_ERROR_STOP=1 -q -f "$file" >/dev/null; then
    die "Falló la ejecución de ${file#"$ROOT"/}"
  fi
}

load_database() {
  log "Creando el esquema de la base '$DB_NAME'"
  run_sql "$ROOT/database/01_schema.sql"

  log "Cargando funciones CRUD"
  local f
  for f in "$ROOT"/database/CRUD/Insertar/*.sql;  do run_sql "$f"; done
  for f in "$ROOT"/database/CRUD/Modificar/*.sql; do run_sql "$f"; done
  for f in "$ROOT"/database/CRUD/Eliminar/*.sql;  do run_sql "$f"; done

  log "Cargando funciones de reportes"
  for f in "$ROOT"/database/Reportes/*.sql; do run_sql "$f"; done

  log "Cargando vistas"
  run_sql "$ROOT/database/03_views.sql"

  # Datos iniciales: estructura base, pacientes, turnos, consultas e informes.
  log "Cargando datos iniciales"
  run_sql "$ROOT/database/Datos de Prueba/deepseek_sql_20260622_f6000b.sql"
  run_sql "$ROOT/database/Datos de Prueba/deepseek_sql_20260622_66b3c9.sql"

  # Los disparadores se cargan antes de los datos masivos: el de informes
  # crea el informe de cada turno nuevo al insertar sus consultas.
  log "Cargando disparadores"
  for f in "$ROOT"/database/Trigger/*.sql; do run_sql "$f"; done

  log "Cargando datos de prueba masivos"
  run_sql "$ROOT/database/Datos de Prueba/04_datos_prueba_masivos.sql"

  log "Ampliando la estructura y el movimiento asistencial"
  run_sql "$ROOT/database/Datos de Prueba/06_datos_ampliados.sql"

  log "Cargando seguimiento de turnos y notificaciones"
  run_sql "$ROOT/database/05_seguimiento_turnos.sql"

  ok "Base '$DB_NAME' cargada con esquema, funciones y datos de prueba."
}

setup_database() {
  (( SKIP_DB )) && return 0

  command -v psql >/dev/null 2>&1 || die "PostgreSQL no está instalado."
  ensure_postgres_running

  if ! db_connect_ok; then
    warn "No se pudo conectar como '$DB_USER' con la contraseña configurada."
    is_local_db || die "Revisa DB_HOST, DB_USER y DB_PASSWORD."

    if confirm "¿Configurar la contraseña de '$DB_USER' en el PostgreSQL local como '$DB_PASSWORD'?"; then
      as_postgres psql -v ON_ERROR_STOP=1 -c "ALTER USER \"$DB_USER\" WITH PASSWORD '$DB_PASSWORD_SQL';" >/dev/null
      ok "Contraseña de '$DB_USER' actualizada."
      db_connect_ok || die "La contraseña se actualizó, pero la conexión sigue fallando. Revisa pg_hba.conf."
    else
      die "Sin conexión a PostgreSQL no se puede preparar la base."
    fi
  fi

  if ! db_exists; then
    log "Creando la base de datos '$DB_NAME'"
    if PGPASSWORD="$DB_PASSWORD" createdb -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" "$DB_NAME" 2>/dev/null; then
      :
    elif is_local_db; then
      as_postgres createdb --owner="$DB_USER" "$DB_NAME"
    else
      die "No se pudo crear la base '$DB_NAME'."
    fi
    ok "Base '$DB_NAME' creada."
  fi

  if db_has_schema; then
    if (( RESET_DB )); then
      warn "Se eliminarán las tablas y datos actuales de '$DB_NAME'."
      if confirm "¿Recrear la base '$DB_NAME' con los datos de prueba?"; then
        load_database
      else
        warn "Se conserva la base actual."
      fi
    else
      ok "La base '$DB_NAME' ya tiene el esquema cargado (usa --reset-db para recrearla)."
    fi
  else
    load_database
  fi
}

# ---------------------------------------------------------------------------
# 4. Dependencias de Maven y .env
# ---------------------------------------------------------------------------
build_backend() {
  (( SKIP_BUILD )) && return 0

  command -v mvn >/dev/null 2>&1 || die "Maven no está instalado."
  log "Descargando dependencias y compilando el backend (puede tardar la primera vez)"
  if ! ( cd "$ROOT/backend" && mvn -q -DskipTests package ); then
    die "Falló la compilación del backend. Revisa la salida de Maven."
  fi
  ok "Backend compilado. Las dependencias quedan en ~/.m2 para arrancar sin conexión."
}

create_env() {
  [[ -f "$ROOT/.env" ]] && { ok "El archivo .env ya existe."; return 0; }

  umask 077
  cat >"$ROOT/.env" <<'EOF'
# Credenciales SMTP para los códigos de recuperación de contraseña.
# En Gmail, MAIL_PASSWORD debe ser una contraseña de aplicación de 16 caracteres
# (https://myaccount.google.com/apppasswords), no la contraseña normal.
# Sin estas variables el sistema funciona, pero no envía correos.
MAIL_USERNAME=
MAIL_PASSWORD=
MAIL_FROM=
EOF
  ok "Creado .env con las variables de correo (opcional)."
}

# ---------------------------------------------------------------------------
# 5. Ejecución
# ---------------------------------------------------------------------------
install_system
install_extensions
setup_database
build_backend
create_env

cat <<EOF

${GREEN}Entorno preparado.${RESET}

  Comprobar el entorno:   ./setup.sh --check
  Arrancar el proyecto:   ./start.sh
  Arrancar sin navegador: NO_OPEN=1 ./start.sh
  Detener:                ./stop.sh
  Abrir:                  http://localhost:8080

  En VS Code:
    · Abre la carpeta del proyecto.
    · Ejecuta la tarea "Proyecto: arrancar" (Ctrl+Shift+B) o pulsa F5.
    · El primer usuario que se registre queda como ADMIN.

  Documentación: docs/Resumen_Proyecto_DW.pdf
EOF
