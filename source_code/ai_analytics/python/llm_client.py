from concurrent.futures import ThreadPoolExecutor, TimeoutError as FuturesTimeoutError
import json
import os
import time
from typing import Any, Iterator
from google import genai
from google.genai import types
from config import Settings

DEFAULT_FALLBACK_MODELS = [
    "gemini-3.5-flash-lite",
    "gemini-3.1-flash-lite",
    "gemini-flash-lite-latest",
]


class GeminiClient:
    def __init__(self, settings: Settings, request_timeout: int = 30) -> None:
        self._timeout = request_timeout
        self._client = genai.Client(api_key=settings.gemini_api_key)
        env_fallbacks = [
            m.strip()
            for m in os.getenv("GEMINI_FALLBACK_MODELS", "").split(",")
            if m.strip()
        ]
        ordered_candidates = [settings.gemini_model] + env_fallbacks + DEFAULT_FALLBACK_MODELS
        self._models = list(dict.fromkeys(ordered_candidates))
        self._active_model = self._models[0]

    @property
    def model_name(self) -> str:
        return self._active_model

    def _call_with_timeout(
        self,
        model: str,
        contents: str,
        config: types.GenerateContentConfig,
    ) -> Any:
        executor = ThreadPoolExecutor(max_workers=1)
        future = executor.submit(
            self._client.models.generate_content,
            model=model,
            contents=contents,
            config=config,
        )
        try:
            return future.result(timeout=self._timeout)
        except FuturesTimeoutError as exc:
            future.cancel()
            raise TimeoutError(
                f"Gemini API timed out after {self._timeout}s on model '{model}'."
            ) from exc
        finally:
            executor.shutdown(wait=False, cancel_futures=True)

    @staticmethod
    def _is_retryable_error(exc: Exception) -> bool:
        message = str(exc).upper()
        return any(
            token in message
            for token in ("503", "UNAVAILABLE", "429", "RESOURCE_EXHAUSTED", "TIMED OUT", "10053")
        )

    def _execute_with_fallback(
        self,
        contents: str,
        config: types.GenerateContentConfig,
        retries_per_model: int = 2,
    ) -> tuple[str, int]:
        last_error: Exception | None = None
        for model in self._models:
            for attempt in range(retries_per_model):
                start = time.perf_counter()
                try:
                    response = self._call_with_timeout(model, contents, config)
                    elapsed_ms = int((time.perf_counter() - start) * 1000)
                    text = (response.text or "").strip()
                    if not text:
                        raise RuntimeError(f"Model '{model}' returned an empty response.")
                    self._active_model = model
                    return text, elapsed_ms
                except Exception as exc:
                    last_error = exc
                    if not self._is_retryable_error(exc):
                        break
                    if attempt < retries_per_model - 1:
                        time.sleep(2 * (attempt + 1))
        raise RuntimeError(f"All Gemini models failed ({self._models}): {last_error}")

    def generate_text(
        self,
        system_instruction: str,
        user_prompt: str,
        temperature: float = 0.1,
        max_output_tokens: int = 1024,
        max_retries: int = 2,
    ) -> tuple[str, int]:
        config = types.GenerateContentConfig(
            system_instruction=system_instruction,
            temperature=temperature,
            max_output_tokens=max_output_tokens,
        )
        return self._execute_with_fallback(user_prompt, config, retries_per_model=max_retries)

    def generate_json(
        self,
        system_instruction: str,
        user_prompt: str,
        temperature: float = 0.1,
        max_output_tokens: int = 2048,
        max_retries: int = 2,
    ) -> tuple[dict[str, Any], int]:
        config = types.GenerateContentConfig(
            system_instruction=system_instruction,
            temperature=temperature,
            max_output_tokens=max_output_tokens,
            response_mime_type="application/json",
        )
        raw_text, elapsed_ms = self._execute_with_fallback(
            user_prompt, config, retries_per_model=max_retries
        )
        cleaned = raw_text.removeprefix("```json").removeprefix("```").removesuffix("```").strip()
        return json.loads(cleaned), elapsed_ms

    def generate_text_stream(
        self,
        system_instruction: str,
        user_prompt: str,
        temperature: float = 0.1,
        max_output_tokens: int = 800,
    ) -> Iterator[str]:
        config = types.GenerateContentConfig(
            system_instruction=system_instruction,
            temperature=temperature,
            max_output_tokens=max_output_tokens,
        )
        last_error: Exception | None = None
        for model in self._models:
            try:
                response = self._client.models.generate_content_stream(
                    model=model,
                    contents=user_prompt,
                    config=config,
                )
                yielded = False
                for chunk in response:
                    if chunk.text:
                        yielded = True
                        self._active_model = model
                        yield chunk.text
                if yielded:
                    return
            except Exception as exc:
                last_error = exc
                if not self._is_retryable_error(exc):
                    raise
        raise RuntimeError(f"Streaming failed across all Gemini models: {last_error}")