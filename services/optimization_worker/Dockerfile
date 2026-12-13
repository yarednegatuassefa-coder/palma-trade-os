FROM python:3.11-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app
COPY services/optimization_worker/requirements.txt ./requirements.txt
RUN python -m pip install --no-cache-dir --only-binary=:all: -r requirements.txt && useradd --create-home --uid 10001 palma
COPY services/optimization_worker/worker.py ./worker.py
USER 10001:10001
ENTRYPOINT ["python", "/app/worker.py"]
