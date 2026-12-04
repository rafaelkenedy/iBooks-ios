import assert from "node:assert/strict";
import { test } from "node:test";
import { generateSuggestions } from "./suggestions.mjs";

test("uses a server-side key and normalizes titles", async () => {
  const result = await generateSuggestions({
    apiKey: "test-key",
    transport: async (url, request) => {
      assert.match(url, /generativelanguage.googleapis.com.*generateContent$/);
      assert.equal(request.headers["x-goog-api-key"], "test-key");
      assert.ok(!url.includes("test-key"));
      assert.equal(JSON.parse(request.body).generationConfig.responseMimeType, "application/json");
      return Response.json({
        candidates: [{
          finishReason: "STOP",
          content: { parts: [
            { thought: true, text: "internal" },
            { text: JSON.stringify({ titles: [" Torto Arado ", "Torto Arado", "", "O Alienista"] }) },
          ] },
        }],
      });
    },
  });
  assert.deepEqual(result, { titles: ["Torto Arado", "O Alienista"] });
});

test("surfaces quota errors", async () => {
  await assert.rejects(generateSuggestions({
    apiKey: "test-key",
    transport: async () => new Response("", { status: 429 }),
  }), /HTTP 429/);
});

test("rejects an incomplete model response", async () => {
  await assert.rejects(generateSuggestions({
    apiKey: "test-key",
    transport: async () => Response.json({ candidates: [{ finishReason: "MAX_TOKENS" }] }),
  }), /incompleta/);
});
