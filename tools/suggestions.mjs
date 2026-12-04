import { randomUUID } from "node:crypto";
import { mkdir, rename, rm, writeFile } from "node:fs/promises";
import { dirname, resolve } from "node:path";
import { pathToFileURL } from "node:url";

export async function generateSuggestions({
  apiKey, model = "gemini-3.1-flash-lite", transport = fetch,
}) {
  if (!apiKey) throw new Error("Defina GEMINI_API_KEY no ambiente de geração.");
  if (!/^gemini-[a-z0-9.-]+$/.test(model)) throw new Error("Identificador de modelo inválido.");

  const url = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`;
  const response = await transport(url, {
    method: "POST",
    headers: { "Content-Type": "application/json", "x-goog-api-key": apiKey },
    signal: AbortSignal.timeout(30_000),
    body: JSON.stringify({
      contents: [{
        parts: [{
          text: "Sugira seis títulos de livros reais para leitores do Brasil, com variedade de gêneros e autores. Retorne só os títulos.",
        }],
      }],
      generationConfig: {
        responseMimeType: "application/json",
        responseSchema: {
          type: "OBJECT",
          properties: { titles: { type: "ARRAY", items: { type: "STRING" }, minItems: 1, maxItems: 6 } },
          required: ["titles"],
        },
      },
    }),
  });
  if (!response.ok) throw new Error(`Gemini respondeu com HTTP ${response.status}.`);
  const payload = await response.json();
  const candidate = payload.candidates?.[0];
  const output = candidate?.content?.parts?.filter(part => !part.thought).map(part => part.text ?? "").join("");
  if (!output || candidate.finishReason !== "STOP") throw new Error("Resposta incompleta do Gemini.");
  const result = JSON.parse(output);
  if (!Array.isArray(result.titles)) throw new Error("Lista de títulos ausente.");
  const titles = [...new Set(result.titles
    .filter(title => typeof title === "string")
    .map(title => title.trim())
    .filter(title => title.length > 0 && title.length <= 120))].slice(0, 6);
  if (titles.length === 0) throw new Error("Nenhum título válido retornado.");
  return { titles };
}

async function main() {
  const path = resolve(process.argv[2] ?? "suggestions.json");
  const result = await generateSuggestions({
    apiKey: process.env.GEMINI_API_KEY,
    model: process.env.GEMINI_MODEL,
  });
  await mkdir(dirname(path), { recursive: true });
  const temporary = `${path}.${randomUUID()}.tmp`;
  try {
    await writeFile(temporary, JSON.stringify(result, null, 2) + "\n", { flag: "wx" });
    await rename(temporary, path);
  } finally {
    await rm(temporary, { force: true });
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  main().catch(error => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
