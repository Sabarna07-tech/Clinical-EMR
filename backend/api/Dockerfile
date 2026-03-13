FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY src/ ./src/

EXPOSE 8000

# No secrets in the image — pass GEMINI_API_KEY via runtime env var
ENV GEMINI_API_KEY=""

CMD ["uvicorn", "src.main:app", "--host", "0.0.0.0", "--port", "8000"]
