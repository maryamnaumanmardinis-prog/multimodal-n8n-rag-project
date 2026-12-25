# Multimodal RAG on Marina Bay Sands (n8n + Gemini Embedding 2 + Supabase)

Ask questions about architectural PDFs, video clips and audio, all searched at once, and get answers with the exact page or timestamp.

**Demo video:** [link](https://youtu.be/7e3avvCdvlU)

## What makes it multimodal

Most RAG systems turn text into vectors. Here, **PDF pages, video, audio and the question itself are all embedded into one shared vector space** by Gemini Embedding 2. Because they share one space, a text question can land next to a drawing, a video clip or a voice recording that means the same thing, with no transcription or captioning step in between.

At answer time the system downloads the **original files** it retrieved and gives them to Gemini, so answers come from the real drawing, not from a text summary of it.

## How it works

```
INGESTION (manual trigger)
Google Drive (90 files) -> download -> base64 -> Gemini Embedding 2 (1536 dims)
  -> L2-normalise -> Supabase pgvector (upsert on chunk_key)

QUESTION (chat)
Chat -> AI agent (Gemini + window memory) -> tool: search_mbs_knowledge
  1. embed the question (same model, same space)
  2. Supabase RPC match_documents_multimodal (cosine, top 5, similarity >= 0.5)
  3. download the matched original files from Drive
  4. Gemini Flash reads the files and answers with citations
```

Everything is one n8n workflow with three entry points: the manual ingestion trigger, the chat trigger, and a sub-workflow trigger the agent's tool calls.

## Use cases

- **Engineering and construction:** search drawings, site videos and meeting recordings together.
- **Customer support:** match screenshots and call recordings to the right answer.
- **Education:** question lecture slides and recorded lectures in one place.
- **Insurance and compliance:** retrieve photos, reports and audio evidence with citations.

## Dataset

90 files: 85 single-page PDFs (two slide decks), 2 audio clips and 3 videos. Each file's range is parsed from its name:

| Type | Pattern | Example |
|---|---|---|
| PDF (1 page) | `<doc>_pSSS-EEE.pdf` | `MBS_Advanced_Construction_p026-026.pdf` |
| Audio / video | `<doc>_tSSS-EEE.mp3/.mp4` | `MBS_Audio_t040-089.mp3` |

Page numbers are the original document's. Times are seconds in the original recording. The audio clips overlap by 5 seconds. See `dataset/SOURCES.md` for credits and licences.

## Setup

1. **Supabase:** create a project and run `supabase/schema.sql` in the SQL Editor. ![Database schema](supabase/schema_diagram.png)
2. **Gemini:** create an API key in Google AI Studio.
3. **Drive:** upload the dataset files to one folder.
4. **n8n:** import `n8n/mbs_multimodal_rag.json` and create credentials:
   - Google Drive (OAuth)
   - Google Gemini (PaLM) API with your key
   - Header Auth with name `apikey` and value your Supabase **secret** key (no `Authorization` header)
5. **Edit the workflow:** set the Drive folder in *List Drive Files*, replace `YOUR_PROJECT_REF` in the *Upsert To Supabase* and *Match Documents* URLs, and select this workflow in the `search_mbs_knowledge` tool node.
6. **Run ingestion** from *Start Ingestion*. Check that Supabase shows 90 rows.
7. **Publish** the workflow and open the chat.

## Settings that mattered

| Setting | Value | Why |
|---|---|---|
| Embedding dimensions | 1536, L2-normalised | Fits an HNSW index and keeps cosine scores consistent |
| `match_count` | 5 | At 3 or 4, the right page sometimes missed the cut because top scores were nearly tied |
| Similarity threshold | 0.5 | Drops junk when nothing relevant exists; it can't improve ranking |
| `mediaResolution` | HIGH | Small labels on drawings were misread at default resolution |
| Answer instruction | Match each number to its shape | Stopped the model listing every number on a plan |
| HTTP timeout | 60 s | n8n Cloud's proxy cuts requests near 100 s |

## Test questions

| # | Question | Expected answer | Source |
|---|---|---|---|
| 0 | How is the new hotel tower oriented and why, and how does the Skyloop differ between its lower and upper levels? | Rotated 45° so its curved wings frame Marina Bay and the Singapore Strait. Lower levels: public observatories, gardens, restaurants. Upper tiers: private pools, cabanas, wellness terrace. | Audio |
| 1 | Why did the Crystal Pavilions need footbridges, and what are the deck width and the pile's diameter and wall thickness? | Alternative access and escape routes; 3.5 m wide; 0.8 m diameter, 19 mm thick. | Advanced Construction p. 45–46 |
| 2 | Do the SkyPark box girder's depth and width in the text match the drawing? | Depth matches at its maximum (33 ft ≈ 10 m; drawing 3.55–10 m). Width differs slightly (12 ft ≈ 3.7 m; drawing 4 m). | Arch 631 p. 21; Advanced Construction p. 26 |
| 3 | Which has the thicker deep Old Alluvium valley, the MICE area or the hotel car park and cooling tower, by how much, and what mainly fills it? | MICE, by 10 m (35 m vs 25 m), filled mainly with soft marine clay. | Arch 631 p. 4 |
| 4 | Which cladding material scores highest on all five criteria, and what is the maximum white cladding panel width? | Fibre-reinforced polymer; 825 mm. | Advanced Construction p. 44 |
| 5 | Why are tension piles unnecessary with the underslab drainage, how far do relief wells go into Old Alluvium, and were the hotel areas covered? | It relieves upward water pressure; 10 m; no, the hotel areas aren't shaded. | Advanced Construction p. 33 |
| 6 | At the Marina Bay Sands signboard, which way for the museum, and (starting again from the sign) for the SkyPark? | Left for Shoppes & Museum; straight ahead for Sands SkyPark. | Video |
| 7 | Between which storeys is the tower's mechanical level, and what does marker 3 on the settlement diagram measure? | 23rd and 24th; differential settlement between the straight and curved walls. | Arch 631 p. 15; Advanced Construction p. 25 |

Questions 1–5 are shown in the demo video. Results vary slightly between runs, so I run each question a few times.

## Limitations

- Retrieval scores of about 0.6 are normal for text-to-page matching. Only the ranking matters, and the top results can be close, so wording changes the order slightly.
- Requests are capped at about 20 MB inline, so the videos were compressed to 720p.
- Audio and video timestamps from Gemini are approximate.
- Pure vector search: no keyword (hybrid) search or reranker.
- Answers can occasionally misread dense diagrams. Check the cited page.
- The `summary` column is intentionally unused.

## Further reading

- [Multimodal Embeddings and RAG: A Practical Guide (Weaviate)](https://weaviate.io/blog/multimodal-guide): background on shared embedding spaces and multimodal RAG design.

## Credits

Built with n8n, Google Gemini and Supabase pgvector. The workflow was built with the help of Claude and n8n's AI agent. 
Slides: Arch 631 student presentation (Scribd) and "Advanced Construction Methods and Techniques" by Pratik Bisht. Audio: generated with ElevenLabs.

## Licence

Code and workflow: MIT. The dataset keeps its original owners' terms.
