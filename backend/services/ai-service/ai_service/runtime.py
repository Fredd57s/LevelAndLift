"""Optional Uvicorn loop factory for local Windows/PostgreSQL development."""
import asyncio


def database_loop():
    return asyncio.SelectorEventLoop()
