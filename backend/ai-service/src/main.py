"""
AI Service — standalone proxy for AI model calls.

This service decouples the mobile app from the AI model entirely.
The mobile app calls /v1/ai/interpret-report; this service proxies to Gemini/OpenAI.

Run:
    pip install -r requirements.txt
    export GEMINI_API_KEY=your-key
    uvicorn src.main:app --reload --port 8001
"""
import os
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from .routes import router


app = FastAPI(
    title="Clinical EMR — AI Service",
    version="0.1.0",
    description="Standalone AI proxy. Accepts structured clinical requests and returns AI interpretations.",
)

app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])
app.include_router(router, prefix="/v1/ai")


@app.get("/health")
async def health():
    api_key_configured = bool(os.environ.get("GEMINI_API_KEY", ""))
    return {
        "status": "ok",
        "ai_backend": "gemini" if api_key_configured else "stub",
        "key_configured": api_key_configured,
    }
