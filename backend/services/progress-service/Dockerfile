FROM python:3.13-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY progress progress
COPY migrations migrations
USER 10001:10001
EXPOSE 8084
HEALTHCHECK --interval=10s --timeout=5s --start-period=30s CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8084/health',timeout=3)" || exit 1
CMD ["python","-m","uvicorn","progress.app:create_app","--factory","--host","0.0.0.0","--port","8084"]
