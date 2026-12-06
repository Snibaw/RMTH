// Assistant d'écriture « Plume » : relances de questions et mise au propre.
// Appelée par l'app avec le jeton de l'utilisateur (vérifié par Supabase).
// Secret requis : ANTHROPIC_API_KEY (supabase secrets set).
import Anthropic from "npm:@anthropic-ai/sdk";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

const SYSTEM_RELANCES =
  "Tu aides une personne à écrire le livre de sa vie, page par page, en répondant à des questions. " +
  "À partir de la question et de ce qu'elle a déjà écrit, propose 2 ou 3 petites questions de relance, " +
  "chaleureuses et concrètes (lieux, personnes, odeurs, émotions, anecdotes), en français, tutoiement. " +
  "Ne juge pas, ne résume pas. Réponds uniquement avec du JSON : {\"questions\": [\"...\", \"...\"]}.";

const SYSTEM_PROPRE =
  "Tu corriges un texte autobiographique écrit en français. Corrige l'orthographe, la grammaire, " +
  "la ponctuation et ajoute des paragraphes si besoin. Garde la voix, le vocabulaire, le style et " +
  "le contenu de la personne : ne rajoute rien, ne retire rien, ne rends pas le texte plus littéraire. " +
  "Réponds uniquement avec le texte corrigé, sans commentaire.";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method" }, 405);

  let body: { mode?: string; question?: string; text?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: "json" }, 400);
  }
  const mode = body.mode;
  const question = (body.question ?? "").slice(0, 1000);
  const text = (body.text ?? "").slice(0, 20000);
  if (mode !== "relances" && mode !== "propre") return json({ error: "mode" }, 400);
  if (mode === "propre" && text.trim().length === 0) return json({ text: "" });

  const client = new Anthropic(); // lit ANTHROPIC_API_KEY
  try {
    const response = await client.messages.create({
      model: "claude-opus-5-5",
      max_tokens: 8000,
      output_config: { effort: "low" },
      system: mode === "relances" ? SYSTEM_RELANCES : SYSTEM_PROPRE,
      messages: [{
        role: "user",
        content: `Question : ${question}\n\nTexte écrit :\n${text || "(rien encore)"}`,
      }],
    });

    if (response.stop_reason === "refusal") return json({ error: "refusal" }, 422);

    let out = "";
    for (const block of response.content) {
      if (block.type === "text") out += block.text;
    }
    out = out.trim();

    if (mode === "propre") return json({ text: out });

    const start = out.indexOf("{");
    const end = out.lastIndexOf("}");
    let questions: string[] = [];
    try {
      const parsed = JSON.parse(out.slice(start, end + 1));
      if (Array.isArray(parsed.questions)) {
        questions = parsed.questions.filter((q: unknown) => typeof q === "string").slice(0, 3);
      }
    } catch {
      questions = out.split("\n").map((l) => l.replace(/^[-*\d.\s]+/, "").trim()).filter(Boolean).slice(0, 3);
    }
    return json({ questions });
  } catch (e) {
    console.error(e);
    return json({ error: "ai" }, 502);
  }
});
