# Dockerfile
FROM python:3.10-slim

WORKDIR /app

# Copiar dependencias primero
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copiar la app
COPY app.py .

# Exponer el puerto para Cloud Run
EXPOSE 8080

# Comando para ejecutar la app con gunicorn (servidor de producción)
# Cloud Run pasa el puerto en la variable PORT (8080 por defecto)
CMD exec gunicorn --bind :${PORT:-8080} --workers 1 --threads 8 app:app
