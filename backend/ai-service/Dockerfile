FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY src/ ./src/

EXPOSE 8001

# Pass secrets at runtime — never bake keys into the image.
# JWT_SECRET must match backend/api's and is required when ENV=production.
ENV GEMINI_API_KEY=""
ENV JWT_SECRET=""

CMD ["uvicorn", "src.main:app", "--host", "0.0.0.0", "--port", "8001"]
