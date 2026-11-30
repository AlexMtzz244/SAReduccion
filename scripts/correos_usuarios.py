#!/usr/bin/env python3
"""Lista perfiles existentes y actualiza su correo en SAReduccion."""

import argparse
import getpass
import os
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Optional


ENV_FILE = Path(__file__).resolve().parents[1] / ".env"

EMAIL_PATTERNS = {
    "ESTUDIANTE": re.compile(
        r"^[A-Za-z0-9_%+-]+(\.[A-Za-z0-9_%+-]+)*@toluca\.tecnm\.mx$",
        re.IGNORECASE,
    ),
    "ASPIRANTE": re.compile(
        r"^[A-Za-z0-9_%+-]+(\.[A-Za-z0-9_%+-]+)*@"
        r"(yahoo\.com\.mx|gmail\.com|hotmail\.com|outlook\.com|live\.com|"
        r"yahoo\.com|icloud\.com)$",
        re.IGNORECASE,
    ),
    "ADMINISTRADOR": re.compile(
        r"^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$",
        re.IGNORECASE,
    ),
}

PROFILE_QUERY = """
    SELECT rol, perfil_id, periodo, anio, nombre_completo, semestre,
           carrera, correo, usuario_oracle
      FROM (
            SELECT 'ESTUDIANTE' AS rol,
                   numero_control AS perfil_id,
                   CAST(NULL AS NUMBER) AS periodo,
                   CAST(NULL AS NUMBER) AS anio,
                   TRIM(nombre || ' ' || primer_apellido ||
                        NVL2(segundo_apellido, ' ' || segundo_apellido, '')) AS nombre_completo,
                   TO_CHAR(semestre) AS semestre,
                   carrera,
                   correo,
                   'ALU_' || UPPER(numero_control) AS usuario_oracle
              FROM Estudiantes
            UNION ALL
            SELECT 'ASPIRANTE',
                   ficha,
                   periodo,
                   anio,
                   TRIM(nombre || ' ' || primer_apellido ||
                        NVL2(segundo_apellido, ' ' || segundo_apellido, '')),
                   TO_CHAR(semestre),
                   CAST(NULL AS VARCHAR2(100)),
                   correo,
                   CAST(NULL AS VARCHAR2(30))
              FROM Aspirantes
            UNION ALL
            SELECT 'ADMINISTRADOR',
                   id_administrador,
                   CAST(NULL AS NUMBER),
                   CAST(NULL AS NUMBER),
                   TRIM(nombre || ' ' || primer_apellido ||
                        NVL2(segundo_apellido, ' ' || segundo_apellido, '')),
                   CAST(NULL AS VARCHAR2(2)),
                   CAST(NULL AS VARCHAR2(100)),
                   correo,
                   UPPER(id_administrador)
              FROM Administradores
           )
     ORDER BY rol, perfil_id, periodo, anio
"""


@dataclass(frozen=True)
class Profile:
    role: str
    profile_id: str
    period: Optional[int]
    year: Optional[int]
    full_name: str
    semester: Optional[str]
    career: Optional[str]
    email: Optional[str]
    oracle_username: Optional[str]
    oracle_user_exists: Optional[bool]

    @property
    def display_id(self):
        if self.role == "ASPIRANTE":
            return f"{self.profile_id}/{self.period}/{self.year}"
        return self.profile_id


def load_driver():
    try:
        import oracledb
    except ImportError as exc:
        raise RuntimeError(
            "Falta python-oracledb. Instálalo con: "
            "python -m pip install -r scripts/requirements.txt"
        ) from exc
    return oracledb


def validate_email(role, value):
    email = value.strip()
    pattern = EMAIL_PATTERNS.get(role)
    if pattern is None or len(email) > 254 or not pattern.fullmatch(email):
        raise ValueError(f"El correo no cumple el formato permitido para {role.lower()}.")
    return email


def oracle_account_status(profile):
    if profile.role == "ASPIRANTE":
        return "No aplica"
    return "Sí" if profile.oracle_user_exists else "No"


def ensure_admin_email_column(cursor):
    cursor.execute(
        """
        SELECT COUNT(*)
          FROM USER_TAB_COLUMNS
         WHERE TABLE_NAME = 'ADMINISTRADORES'
           AND COLUMN_NAME = 'CORREO'
        """
    )
    if cursor.fetchone()[0] == 0:
        raise RuntimeError(
            "El esquema no contiene Administradores.correo. Actualiza el esquema "
            "antes de usar esta herramienta."
        )


def fetch_profiles(connection):
    cursor = connection.cursor()
    try:
        ensure_admin_email_column(cursor)
        cursor.execute(PROFILE_QUERY)
        rows = cursor.fetchall()
        cursor.execute("SELECT USERNAME FROM ALL_USERS")
        oracle_users = {row[0].upper() for row in cursor.fetchall()}
    finally:
        cursor.close()

    profiles = []
    for role, profile_id, period, year, name, semester, career, email, username in rows:
        account_exists = (
            username.upper() in oracle_users if role != "ASPIRANTE" else None
        )
        profiles.append(
            Profile(
                role=role,
                profile_id=profile_id,
                period=period,
                year=year,
                full_name=name,
                semester=semester,
                career=career,
                email=email,
                oracle_username=username,
                oracle_user_exists=account_exists,
            )
        )
    return profiles


def print_profiles(profiles):
    if not profiles:
        print("\nNo hay perfiles registrados.")
        return

    print("\nPerfiles registrados:")
    for index, profile in enumerate(profiles, start=1):
        semester = profile.semester or "-"
        career = profile.career or "-"
        email = profile.email or "(sin correo)"
        account = oracle_account_status(profile)
        if profile.oracle_username:
            account = f"{account} ({profile.oracle_username})"
        print(
            f"{index}. {profile.role} | {profile.display_id} | {profile.full_name} | "
            f"Semestre: {semester} | Carrera: {career} | Correo: {email} | "
            f"Cuenta Oracle: {account}"
        )
    print(f"Total: {len(profiles)}")


def choose_profile(profiles):
    choice = input("Número del perfil a actualizar (0 para cancelar): ").strip()
    if choice == "0":
        return None
    if not choice.isdigit() or not 1 <= int(choice) <= len(profiles):
        raise ValueError("Selecciona uno de los números mostrados.")
    return profiles[int(choice) - 1]


def update_profile_email(connection, driver, profile, email):
    email = validate_email(profile.role, email)
    cursor = connection.cursor()
    try:
        if profile.role == "ESTUDIANTE":
            cursor.execute(
                "UPDATE Estudiantes SET correo = :email WHERE numero_control = :id",
                email=email,
                id=profile.profile_id,
            )
        elif profile.role == "ASPIRANTE":
            cursor.execute(
                """
                UPDATE Aspirantes
                   SET correo = :email
                 WHERE ficha = :ficha AND periodo = :periodo AND anio = :anio
                """,
                email=email,
                ficha=profile.profile_id,
                periodo=profile.period,
                anio=profile.year,
            )
        elif profile.role == "ADMINISTRADOR":
            cursor.execute(
                """
                UPDATE Administradores
                   SET correo = :email
                 WHERE id_administrador = :id
                """,
                email=email,
                id=profile.profile_id,
            )
        else:
            raise ValueError("El perfil seleccionado no es válido.")

        if cursor.rowcount != 1:
            connection.rollback()
            raise RuntimeError("El perfil ya no existe o no se actualizó de forma única.")
        connection.commit()
    except driver.Error:
        connection.rollback()
        raise
    finally:
        cursor.close()


def parse_args():
    parser = argparse.ArgumentParser(
        description="Lista perfiles existentes y actualiza sus correos."
    )
    parser.add_argument("--host", default=os.environ.get("ORACLE_HOST", "127.0.0.1"))
    parser.add_argument(
        "--port", type=int, default=int(os.environ.get("ORACLE_PORT", "1522"))
    )
    parser.add_argument(
        "--service", default=os.environ.get("ORACLE_DATABASE", "XEPDB1")
    )
    parser.add_argument(
        "--app-user", default=os.environ.get("ORACLE_APP_USER", "SA_REDUCCION")
    )
    return parser.parse_args()


def load_app_password():
    try:
        env_lines = ENV_FILE.read_text(encoding="utf-8").splitlines()
    except FileNotFoundError:
        return None
    except OSError as exc:
        raise RuntimeError(
            "No se pudo leer .env para obtener ORACLE_APP_PASSWORD."
        ) from exc

    for line in env_lines:
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        key, separator, value = line.partition("=")
        if not separator or key.strip() != "ORACLE_APP_PASSWORD":
            continue
        value = parse_env_value(value)
        return value or None
    return None


def parse_env_value(value):
    value = value.strip()
    if not value:
        return ""
    if value[0] in ("'", '"'):
        closing_quote = value.find(value[0], 1)
        if closing_quote == -1:
            raise RuntimeError(
                "ORACLE_APP_PASSWORD en .env tiene comillas sin cerrar."
            )
        remainder = value[closing_quote + 1:].strip()
        if remainder and not remainder.startswith("#"):
            raise RuntimeError(
                "Formato inválido para ORACLE_APP_PASSWORD en .env."
            )
        return value[1:closing_quote]
    return re.split(r"\s+#", value, maxsplit=1)[0].strip()


def is_invalid_credentials(exc):
    error = exc.args[0] if exc.args else None
    return getattr(error, "code", None) == 1017


def connect_to_oracle(driver, user, dsn):
    password = load_app_password()
    if password:
        print(
            "Probando ORACLE_APP_PASSWORD desde el archivo .env.",
            file=sys.stderr,
        )
        try:
            return driver.connect(user=user, password=password, dsn=dsn)
        except driver.Error as exc:
            if not is_invalid_credentials(exc):
                raise
            print(
                "La contraseña de ORACLE_APP_PASSWORD fue rechazada. "
                "Solicitando otra contraseña.",
                file=sys.stderr,
            )
    else:
        print(
            "No se encontró ORACLE_APP_PASSWORD en .env. "
            "Se solicitará la contraseña.",
            file=sys.stderr,
        )

    password = getpass.getpass(f"Contraseña de {user}: ")
    return driver.connect(user=user, password=password, dsn=dsn)


def main():
    args = parse_args()
    if not 1 <= args.port <= 65535:
        print("El puerto debe estar entre 1 y 65535.", file=sys.stderr)
        return 2
    try:
        driver = load_driver()
    except RuntimeError as exc:
        print(exc, file=sys.stderr)
        return 2

    dsn = driver.makedsn(args.host, args.port, service_name=args.service)
    try:
        connection = connect_to_oracle(driver, args.app_user, dsn)
    except driver.Error as exc:
        print(f"No se pudo conectar al esquema de aplicación: {exc}", file=sys.stderr)
        return 1
    except RuntimeError as exc:
        print(exc, file=sys.stderr)
        return 1

    try:
        while True:
            print("\n=== Correos de perfiles SAReduccion ===")
            print("1. Listar perfiles")
            print("2. Seleccionar perfil y cambiar correo")
            print("0. Salir")
            choice = input("Selecciona: ").strip()
            try:
                if choice == "0":
                    return 0
                if choice == "1":
                    print_profiles(fetch_profiles(connection))
                elif choice == "2":
                    profiles = fetch_profiles(connection)
                    print_profiles(profiles)
                    if not profiles:
                        continue
                    profile = choose_profile(profiles)
                    if profile is None:
                        continue
                    new_email = input("Nuevo correo: ")
                    update_profile_email(connection, driver, profile, new_email)
                    print(f"Correo de {profile.display_id} actualizado.")
                else:
                    raise ValueError("Selecciona una opción válida (0-2).")
            except (ValueError, RuntimeError) as exc:
                print(f"No se completó la operación: {exc}")
            except driver.Error as exc:
                connection.rollback()
                print(f"Oracle rechazó la operación: {exc}")
    except (EOFError, KeyboardInterrupt):
        connection.rollback()
        print("\nSaliendo.")
        return 0
    finally:
        connection.close()


if __name__ == "__main__":
    sys.exit(main())
