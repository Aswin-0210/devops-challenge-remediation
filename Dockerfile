FROM python:3.9-slim

WORKDIR /app

COPY app/requirements.txt .

RUN pip install --no-cache-dir -r requirements.txt

COPY app/ /app/

RUN useradd -u 10001 -m appuser

USER 10001

EXPOSE 80

CMD ["python", "main.py"]