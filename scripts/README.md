# Scripts de SAReduccion

Ejecuta los comandos desde la carpeta raíz del proyecto. No compartas el archivo
`.env`: contiene credenciales.

## Preparar la conexión a Oracle

Inicia Oracle con Docker y espera a que esté saludable:

```bash
docker compose up -d oracle-db
docker compose ps
```

Instala el controlador de Python si aún no está instalado:

```bash
python3 -m pip install -r scripts/requirements.txt
```

## Herramientas

- **`correos_usuarios.py`**: lista estudiantes, aspirantes y administradores, y
  permite actualizar el correo de un perfil. Usa `SA_REDUCCION` y lee
  `ORACLE_APP_PASSWORD` exclusivamente del `.env` raíz. Si no encuentra la
  variable o Oracle rechaza la clave, solicita otra de forma oculta. Para
  ejecutarlo:

  ```bash
  python3 scripts/correos_usuarios.py
  ```

- **`smtp-brevo-check.py`**: envía un correo real de prueba por Brevo a
  `TEST_MAIL_TO`. Carga las variables de `.env.brevo` en la terminal y ejecútalo:

  ```bash
  set -a
  . ./.env.brevo
  set +a
  python3 scripts/smtp-brevo-check.py
  ```

- **`test_correos_usuarios.py`**: prueba la lectura de la contraseña y el reintento
  de conexión. No requiere conectarse a Oracle:

  ```bash
  python3 -m unittest discover -s scripts -p 'test_*.py'
  ```

## Consultar logs de Docker

```bash
docker compose ps                         # Estado de los contenedores
docker compose logs --tail=100 oracle-db  # Inicio y errores de Oracle
docker compose logs --since=10m backend   # Eventos recientes del backend
docker compose logs -f backend            # Seguir logs en tiempo real
```

Pulsa `Ctrl+C` para dejar de seguir los logs; esto no detiene los contenedores.

Si cambiaste .env después de crear el contenedor, aplica los valores recreando solo el backend:docker compose --profile full-stack up -d --force-recreate backend