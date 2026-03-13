FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY src/ ./src/

EXPOSE 8001

# Pass GEMINI_API_KEY at runtime — never bake keys into the image
ENV GEMINI_API_KEY=""

CMD ["uvicorn", "src.main:app", "--host", "0.0.0.0", "--port", "8001"]
