---
name: video-shot-prompts
description: Analyze and faithfully reconstruct local, Douyin, or TikTok pet wool-felting process videos into storyboard prompts, previews, and review videos. When no video is supplied, find an eligible Douyin pet-felting process video through TiKHub, reproduce its shot/process blueprint with bundled music, and publish only after explicit approval.
---

# Video Shot Prompts

## Overview

Turn a local video into a visually faithful shot list and reusable prompts. Preserve the source video's actual craft stage, camera framing, hand actions, material state, lighting, background, subject identity, capture quality, and aspect ratio. Favor evidence density over decorative wording: a useful prompt records the exact visible state and physical change, not merely the general activity.

## Persistent asset library

Store durable assets outside the per-conversation workspace so they remain available in later tasks. Use `${VIDEO_ASSET_LIBRARY:-$PWD/media-library}` by default, or the absolute path in `VIDEO_ASSET_LIBRARY` when it is set:

| Asset | Directory |
| --- | --- |
| Downloaded source videos | `source-videos/` |
| Extracted or licensed music | `music/` |
| Generated storyboard/product images | `generated-images/` |
| Finished slideshow and rendered videos | `generated-videos/` |
| Buffer receipts, metric history, and reports | `buffer/` |

Use timestamped, descriptive filenames and never overwrite an existing library asset. The task `work/` directory is only for transient frames, contact sheets, and retries. Save a generated image or finished video to the library as its canonical copy; create a task-local copy only when a tool requires one. Reuse library assets by their absolute paths in later conversations.

Before the first asset write, create any missing library directories with `mkdir -p ${VIDEO_ASSET_LIBRARY:-$PWD/media-library}/{source-videos,music,generated-images,generated-videos}`. The download and slideshow scripts create their own parent folders automatically; image-generation outputs require the target `generated-images/` directory to exist.

## Preflight and configuration discovery

Before analyzing or publishing, check the actual skill directory and executable health. Do not infer that configuration is missing just because it is not inside the user's current video workspace:

- Skill directory: use the absolute path reported by the installer. The default is `${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/`. If installed with `--install-dir`, substitute that directory for the default in every command below.
- Image generation routing: check whether a native ImageGen (`image-gen`) tool is available before reading or using any APIYi credential. When it is available, use native ImageGen for all preview generation and image editing. Read the first non-empty, non-comment line of `.apiyi-key` only when native ImageGen is unavailable and the APIYi fallback is actually needed.
- TiKHub API key: read the first non-empty, non-comment line of `.tikhub-api-key` in that directory.
- Buffer API key: read the first non-empty, non-comment line of `.buffer-api-key` in that directory, or use `BUFFER_API_KEY`.
- Tencent COS key: prefer `TENCENTCLOUD_SECRET_ID` and `TENCENTCLOUD_SECRET_KEY`; local fallbacks are `.tencent-cos-secret-id` and `.tencent-cos-secret-key`. The same credentials maintain the metadata-only reproduction-history manifest and upload approved media through the official `cos-nodejs-sdk-v5` dependency. Use a dedicated CAM sub-user limited to the required objects in `codex-1306142582`, never a root account key.
- Verify `ffprobe -version` before running frame extraction. If it fails with a macOS `dyld` message such as `libxcb.1.dylib` missing, report the exact missing library and repair the local Homebrew dependency before claiming that the source video is unreadable. Do not silently switch tools or alter the original video.
- Text overlays require either FFmpeg with the `drawtext` filter or ImageMagick (`magick` or `convert`). Check for one of these renderers before overlay work and report the missing dependency if neither is available.

## Western market defaults

When the user targets Europe or the United States, treat the audience as the primary content constraint:

- Write generation prompts, titles, captions, hooks, and calls to action in natural English. Use US English for `us`, UK English for `uk`, and neutral international English for `eu`.
- Adapt references, idioms, spelling, units, and calls to action to the selected market. Do not translate Chinese phrasing literally, use China-specific platform language, or put Chinese text in the creative unless explicitly requested.
- Keep the first caption line as a clear English hook. Describe the actual craft or product state, avoid unsupported claims, and use a restrained CTA appropriate to the platform.
- For Buffer scheduling to a mixed Europe-and-US audience, use one shared publication instant at `13:00 America/New_York` on the chosen day. This normally reaches the US West Coast at 10:00, London at 18:00, and Berlin at 19:00; use timezone-aware conversion because daylight-saving transitions can temporarily shift the European times. Pass the resulting future ISO timestamp with `--date` so every selected channel publishes simultaneously. For a single-market campaign, use `09:00`, `13:00`, or `19:00` in that market's timezone unless audience data supports another time.
- Treat C2PA and other provenance metadata as part of the asset's authenticity record. Preserve it when present and do not strip or falsify AI-origin information.

## Workflow

### 0. Route no-video requests and scheduled drafts

When no source video is supplied, search TiKHub for a complete pet wool-felting
making process rather than inventing a source:

```sh
node "${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/scripts/manage-reproduction-history.js" --init
node "${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/scripts/search-douyin-references.js" \
  --min-likes 100 --max-duration 180 \
  --max-results 8 --pages 3 --refresh-every 30
```

The search script reads the metadata-only COS object
`buffer-media/reproduced-videos.json` and excludes matching Douyin IDs or source
URLs before returning candidates. Do not silently bypass this check if COS
credentials are missing or the manifest is malformed; report the problem rather
than knowingly selecting a possibly repeated source. Use
`manage-reproduction-history.js --list` to inspect the sanitized history without
printing credentials.

For scheduled no-video runs, start by letting the search script choose its
default keyword instead of passing `--keyword`. It rotates through pet-felting
process queries and resumes each query from the cursor stored in
`buffer-media/douyin-search-state.json`. The default pool is
`羊毛毡 宠物 制作`, `羊毛毡 宠物定制 制作过程`, `羊毛毡 猫 制作`, and
`羊毛毡 狗 制作`. A query normally continues deeply for 30 uses before one
head-page refresh checks for newly published videos. The state file is
metadata-only and separate from reproduction history. Pass `--keyword` only for
a deliberate continuation of the keyword returned by the initial scheduled
search; explicit queries retain that keyword's saved cursor and full pagination
context.
Do not delete or reset search state merely because a page contains only duplicate
or ineligible results.

TiKHub V2 pagination requires the returned `cursor`, `search_id`, and
`backtrace` together. The search helper persists all three values per keyword
and sends them on the next request. Search in three-page batches. When a batch
returns zero candidates and `hasMore` is true, immediately run another
three-page batch with the returned `keyword` passed explicitly and
`--refresh-every 30`; keep doing so rather than ending the scheduled run. When
candidates pass metadata checks, inspect them in comprehensive-search order. If
every candidate is rejected for content, continue the same keyword from its
newly saved cursor. If `hasMore` becomes false, start the next default keyword
and apply the same process. Stop only when visual inspection confirms a
genuinely eligible reference or all default keywords have been exhausted in the
current run. A metadata-eligible item does not prove that the video contains a
complete construction process, so never stop pagination merely because likes
and duration pass their thresholds.

Likes are an eligibility threshold, not a ranking signal: preserve TiKHub's
comprehensive search order and select the first genuinely relevant result whose
reported like count is greater than 100 and whose duration is at most 180
seconds. Reject finished-product showcases, generic wool-felting clips, and
videos that do not visibly show a pet construction process. The Search series
may require many requests. Continue pagination through empty, duplicate-only,
and ineligible batches; do not treat those as a successful stopping condition.
Stop only after visual inspection confirms a genuinely eligible reference, not
after metadata filtering alone. Do not use additional pages to rank eligible
videos by likes.
Record the selected URL, author, description, like count, and duration.

Download the selected video and reconstruct it faithfully. Use its complete
shot sequence as the blueprint: preserve the chronological construction stages,
shot boundaries, perspective, framing, hand/tool actions, material transitions,
editing rhythm, transition pattern, and final reveal logic. The output must
remain a pet wool-felting making video, not a generic craft concept inspired by
the source. Generate new frames for the reconstructed pet and do not reuse the
source video's pixels, overlays, watermark, or audio.

For scheduled cloud drafts, first update the GitHub checkout with
`git pull --ff-only origin main`, run the installer as shown in the scheduled-review prompt, and then
read the newly installed `SKILL.md`. Require a clean checkout and never reset or
discard user changes. Use the ready prompt in
`references/scheduled-review-prompt.md`.

Before choosing the next draft's hook, opening frame, or pacing, follow
[`references/notion-performance-reports.md`](references/notion-performance-reports.md)
and read the latest report from the Notion page titled `视频表现报告`. Treat
Notion as the durable feedback source and the local `buffer/reports/` directory
as an operational cache. Apply a reported pattern only when it is supported by
at least three sent posts on the same or genuinely comparable channel.

### 1. Inspect the source

If the source is a Douyin or TikTok share link rather than a local file, download it first through TiKHub. The key is read locally from `.tikhub-api-key`; do not paste it into a command, prompt, log, or source file:

```sh
node ${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/scripts/download-douyin.js \
  --url "https://v.douyin.com/..."
```

For TikTok, use the dedicated downloader. Add `--audio-output` when the user asks to reuse the reference video's music; it downloads the source music track alongside the video and prints its credited title and artist when available:

```sh
node ${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/scripts/download-tiktok.js \
  --url "https://vm.tiktok.com/..." \
  --extract-audio
```

The Douyin downloader calls `GET https://api.tikhub.io/api/v1/douyin/web/fetch_one_video_by_share_url`; the TikTok downloader calls `GET https://api.tikhub.io/api/v1/tiktok/app/v3/fetch_one_video_by_share_url_v2`. Both pass `share_url` with Bearer authentication, try the network directly first, and use the configured local proxy only after a direct network failure. Use only videos and audio that the user has permission to download and repurpose.

- Confirm the local video is readable.
- Use `ffprobe` to collect duration, dimensions, frame rate, and codecs.
- Preserve the original orientation. A 576x1024 source is vertical 9:16; do not silently rewrite it as landscape.
- Extract an initial contact sheet at about 1 frame per second. For short videos, sample every 0.5-1 second; for longer videos, use roughly 20-40 representative frames.
- Treat this initial contact sheet only as a sequence overview. Do not use it as the sole evidence for final shot boundaries or detailed prompts.
- For every candidate shot, extract full-resolution frames at its beginning, middle, and end. Sample at 3-5 frames per second around fast craft actions, material changes, or suspected cuts.
- When a transition or action is ambiguous, inspect adjacent full-resolution frames on both sides of the timestamp. Continue sampling until the tool direction, contact point, and material state are visible.

Typical commands:

```sh
ffprobe -v error -show_entries format=duration:stream=width,height,r_frame_rate,codec_name \
  -of default=noprint_wrappers=1 "input.mp4"
ffmpeg -y -i "input.mp4" -vf "fps=1,scale=480:-1" "work/frame_%03d.jpg"
ffmpeg -y -ss 00:04 -i "input.mp4" -t 3 -vf "fps=4" "work/detail_%03d.png"
```

Use contact sheets for scanning the sequence, then inspect keyframes individually. Do not infer a precise action from a tiny thumbnail when the action affects the prompt. If full-resolution frames contradict the initial contact-sheet interpretation, correct the timeline before writing prompts.

### 2. Identify real shot boundaries

Split on meaningful visual changes, not fixed one-second intervals. A new shot normally starts when at least one of these changes:

- camera angle, distance, or surface;
- subject or material stage;
- hand position and tool/action;
- background or reference subject;
- composition changes from head to body, body to finished reveal, or craft process to comparison.

Detect both hard edits and continuous state changes. A single uninterrupted camera take may still require multiple prompt shots when the action changes from shaping a muzzle to attaching colored wool, or when loose fibers become an attached patch. Each prompt must describe one visual moment or one coherent material transformation.

Use this mandatory two-pass segmentation process:

1. Mark coarse boundaries from the overview contact sheet and, when useful, scene-change detection.
2. Resample each candidate boundary at 3-5 fps and adjust it using full-resolution frames.

For each shot, record an approximate start and end time. Use ranges such as `00:04.3-00:06.2` when sub-second precision matters. Mention uncertainty instead of inventing exact cuts. Never combine visibly different subjects, material stages, or actions merely because they occur within the same two-second interval.

### 3. Track continuity

Maintain a compact continuity table:

| Field | What to track |
|---|---|
| Subject | species, breed/type, color, size, unfinished or finished state |
| Material | loose roving, partially compacted fibers, attached patch, finished surface |
| Tool | needle, handle color, scissors, fingers, brush, etc. |
| Action | gather, pinch, wrap, poke, compress, attach, trim, reveal |
| Camera | first-person, overhead, macro, handheld, distance, orientation |
| Setting | pine desk, foam pad, fabric, background reference subject |
| Lighting | warm indoor, flat phone light, soft daylight, shadows |
| Capture character | casual smartphone still, compression, motion blur, focus falloff, polished or ordinary |

The next prompt must continue from the previous state. If one shot shows loose brown wool being placed on a torso, the next should show that same wool being poked or compressed, not a finished body.

Before writing prose, create a micro-state record for every shot:

| Required field | Question to answer from inspected frames |
|---|---|
| Existing state | What is already completed and visibly present before this action? |
| Active change | What exactly are the hands and tool doing now? |
| Material transition | What changes from loose to attached, flat to shaped, unfinished to refined? |
| End state | What is newly formed by the end, and what remains unfinished? |
| Action geometry | Which hand supports what, what is the tool angle, and where is the contact point? |
| Anchor features | Which nose, eyes, muzzle, cheeks, markings, limbs, or proportions must remain visible? |
| Imperfections | Which stray fibers, uneven edges, gaps, loose tufts, or handmade irregularities are visible? |
| Capture style | What phone-camera, focus, lighting, compression, or motion characteristics are visible? |

Write `uncertain` for a field that cannot be verified. Do not silently replace missing evidence with a generic or polished interpretation.

### 4. Write each prompt

First decide the requested output mode:

- For an image or storyboard frame, freeze one specific micro-moment. Describe the visible state at that instant rather than summarizing the whole action.
- For a generated video clip, describe a physically plausible start state, action progression, and end state. Use explicit temporal language such as `at first`, `as the needle repeatedly pokes`, and `by the end`.
- If the user does not specify a mode, default to a detailed video-still prompt and label it as such when the distinction matters.

Write one English prompt per shot. Prefer this order:

1. shot type and camera perspective;
2. existing subject state and anchor features;
3. real hands, support grip, and physical action;
4. tool appearance, angle, and exact contact point;
5. material transition and current degree of completion;
6. visible colors, shape, texture, stray fibers, and imperfections;
7. background and surface;
8. light, focus, motion blur, compression, and phone-camera character;
9. aspect ratio and composition.

Use concrete visual language:

- `loose, airy, frizzy wool roving` instead of `beautiful wool`;
- `one hand supports the underside while the other hand pokes diagonally with a beige wooden-handled felting needle` instead of `someone makes a dog`;
- `still unfinished, with stray fibers sticking out` whenever the source is visibly in progress.

Avoid vague filler such as `gentle hand movement`, `realistic craft detail`, `beautiful handmade object`, or `high-detail texture` unless it follows concrete visible evidence. Name the action, direction, contact point, surface state, and imperfection instead.

Do not omit features that are already complete merely because they are not changing. If the frame already contains a tiny black nose, curved closed eyes, a short flat muzzle, and rounded puffy cheeks, include them so the generator does not invent a different face or breed.

Keep the prompt faithful to the source rather than improving it. Translate visible capture artifacts into prompt language such as `casual smartphone video still`, `slightly compressed phone-camera quality`, `mild motion blur`, or `ordinary warm indoor lighting` when supported by the frames. Do not turn casual phone footage into polished product photography unless the source is actually polished.

### 5. Add negative prompts

Include a short negative prompt when generation is likely to drift. Derive it from the inspected frame and the most likely model errors, in this priority order:

1. wrong temporal stage or completion level;
2. wrong subject identity, breed, or facial state;
3. wrong material or surface quality;
4. wrong action, tool, or attachment state;
5. wrong camera style, orientation, or scale;
6. unwanted overlays.

Target observed failure modes:

- wrong stage: `not a finished sculpture`, `not already completed`;
- wrong identity: `not a poodle`, `not a bichon frise` when the source is a Shih Tzu-like dog;
- wrong medium: `not smooth synthetic fur`, `not plastic`, `not cartoon`;
- wrong framing: `not horizontal`, `not a studio macro photo`;
- wrong action: `not merely holding the wool`, `not a finished ear`;
- unwanted overlays: `no subtitles, no logo, no watermark`.

Prefer explicit contrastive phrases such as `not a finished dog`, `not open eyes`, `not a perfectly attached ear`, and `not a clean studio macro photo` when those are the primary risks. Do not add a generic long negative list if it contradicts the source. Do not say `no dog in background` if the source visibly contains a reference dog.

### 6. Compare a supplied reference image

When the user supplies a generated image or asks why it differs from the video, compare:

- temporal stage: too early, too late, or correct;
- subject identity and silhouette;
- material looseness, fiber direction, and unfinished quality;
- tool type, hand anatomy, and action direction;
- framing, aspect ratio, subject scale, and camera distance;
- surface, background objects, light temperature, and focus;
- realism level and phone-video artifacts.

State the most important mismatch first. Then rewrite the prompt with explicit correction phrases. Use `not ...` constraints for the top two or three errors, not every possible error.

### 7. Handle “下一张/下一个分镜”

When the user asks for the next shot without restating the video:

- use the established timeline and continuity table;
- identify the next meaningful visual state from the video, not the next generic craft action;
- state the shot title in Chinese;
- provide one English prompt and a concise negative prompt;
- call out the one detail that must not drift.

If the user corrects the stage, accept the correction and re-anchor to the actual video sequence. Do not defend the earlier guess.

### 8. Generate preview images (default: on)

After completing the shot analysis (steps 1-5), generate 8-15 user-facing
storyboard preview images for a complete video by default—do not stop at prompts
alone. The identity anchor reused as the final-product preview counts toward this
total. Choose the count from the source's meaningful construction stages and
shot structure; do not pad the sequence with near-duplicates. If the source has
fewer than eight cuts, split continuous work only at genuine action or material-
state changes. If it has more than fifteen cuts, retain the full timeline mapping
but combine only adjacent, visually continuous moments into representative
generated previews. A request for one specific next shot is exempt from this
full-video range. Only skip generation if the user explicitly asks for prompts
only.

Use native ImageGen (`image-gen`) whenever that tool is available in the current environment. This priority is mandatory: do not call `scripts/generate_image.py`, APIYi, or another external image API merely because its credential is configured. Use the APIYi helper only when native ImageGen is unavailable. Keep the same continuity, stage-anchor, realism, inspection, and review requirements regardless of which generator is used.

Use a three-anchor continuity strategy. The goal is to keep the generated sequence consistent and source-realistic without returning near-duplicates of the video frames.

1. **Find the final-product frame first.** Before generating the storyboard previews, locate the clearest finished-subject moment near the end of the source video. Prefer a frame where the final craft/object is fully visible, well lit, and representative of the subject identity. Extract this frame as an internal analysis reference such as `work/final-product-frame.jpg`.
2. **Create an identity anchor image.** Generate one fresh preview that recreates the final-product frame's subject identity and capture style. Do not pass the source video frame as `--reference` unless the user explicitly requests an edit or near-copy. Use the extracted frame only for visual analysis while writing the prompt. Save the canonical result under `generated-images/` in the persistent asset library.
3. **Treat the identity anchor as the final-product preview.** If the storyboard includes a final reveal, completed object, or product-comparison shot, reuse the canonical library identity-anchor file instead of generating another final-product image. In the shot list, note that the final shot reuses the identity anchor. Only create a separate final-shot image when the final shot has a different required composition from the anchor, such as a comparison against a reference subject or a wider reveal.
4. **Use the same identity anchor for other previews.** For every non-final storyboard shot, pass the identity anchor image with `--reference` to preserve subject identity, proportions, material quality, and capture style. Do not chain each generated shot into the next one by default, because this accumulates drift. Use the previous shot as reference only for a local continuation where the user explicitly wants that behavior.
5. **Add a stage anchor in every prompt.** Each shot prompt must explicitly override the anchor image's finished state with the shot's actual source-video stage: `early loose wool base`, `separate glass eyes`, `white bald felt face`, `new pink nose`, `untrimmed gray wool`, `whisker insertion`, etc. Include `preserve identity only; change the construction stage and action` when using the identity anchor for an earlier or unfinished stage.
6. **Add a realism anchor in every prompt.** Repeat the source capture qualities: vertical smartphone still, gray felt work mat, green cutting mat edge when visible, real hands, warm indoor light, mild motion blur, phone compression, handmade fibers, and imperfect craft-table realism.
7. **Avoid source-frame cloning.** Passing an extracted video frame as `--reference` often makes image edit mode return an image that is nearly identical to the frame. Use source frames for inspection and prompt writing; use the generated identity anchor for continuity. If a source-frame reference is necessary, say that the output may become a near-copy and ask the user before spending the generation call.
8. Use `--mask` only for a local redraw. The mask must be a same-size PNG with alpha; transparent pixels mark the redraw area.

Identity anchor generation:

```sh
python3 ${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/scripts/generate_image.py \
  --prompt "<Fresh English prompt recreating the final product identity from inspected frames, not a frame copy> Avoid: <negative prompt>" \
  --output "${VIDEO_ASSET_LIBRARY:-$PWD/media-library}/generated-images/identity-anchor-<timestamp>.jpg"
```

Storyboard shot using the identity anchor as a reference:

```sh
python3 ${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/scripts/generate_image.py \
  --reference "${VIDEO_ASSET_LIBRARY:-$PWD/media-library}/generated-images/identity-anchor-<timestamp>.jpg" \
  --prompt "<Prompt preserving identity only while changing to this shot's actual stage and action> Avoid: <negative prompt>" \
  --output "${VIDEO_ASSET_LIBRARY:-$PWD/media-library}/generated-images/shot-02-<timestamp>.jpg"
```

Put the APIYi key on the first line of `${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/.apiyi-key`. The script uses `POST https://api.apiyi.com/v1/images/generations` for the first shot and `POST https://api.apiyi.com/v1/images/edits` when `--reference` is supplied. Both modes decode `data[0].b64_json` into the requested image file. Use the default `1152x2048`, `medium`, and JPEG quality 90 for a vertical 9:16 preview. Override `--size`, `--quality`, `--output-format`, or `--output-compression` only when the shot requires it.

Use `--base-url https://b.apiyi.com/v1` only as a manual fallback after a failed call. Do not automatically retry or fail over: the API is synchronous, and a disconnected or timed-out client request may still be completing and billable. Do not copy API keys into prompts, output files, terminal logs, or source control.

For a still image, combine the positive prompt and only the highest-priority negative constraints in one API prompt, using an `Avoid:` clause. Keep the actual aspect ratio, temporal stage, physical action, and capture style intact. Save user-facing generated images under `generated-images/` in the persistent asset library, inspect the resulting image, and compare it against the reference frame before presenting it.

If the API returns an error, report its status and a concise sanitized message. Do not retry automatically when generation may incur usage or cost; ask the user whether to retry or revise the prompt.

### 8a. Add text overlays (default: on)

After all 8-15 storyboard previews pass visual inspection, add concise overlay
copy before rendering the slideshow. Read
[`references/text-overlays.md`](references/text-overlays.md), create one text
entry per image, and run:

```sh
node ${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/scripts/add-text-overlays.js \
  --input "<generated-images directory>" \
  --texts "<texts.json>" \
  --output "<generated-images directory>/overlaid"
```

Use the overlaid directory as the slideshow input. The first image carries the
opening hook, middle images describe or react to visible construction progress,
and the final image carries the payoff or restrained CTA. Write reactions and
story progression rather than generic stage labels. Default to short natural
English for Western audiences, manual line breaks of roughly 4-6 words, no
emoji, and no unsupported claims. The renderer applies dynamic sizing, automatic
wrapping, white text with a black outline, and vertical safe zones.

Inspect every rendered overlay before video creation. Move the text block with
`--y-percent` or revise the line breaks when it covers the hands, tool contact
point, pet face, or important wool transition. Skip overlays only when the user
explicitly requests clean imagery or the source format clearly depends on no
text.

### 9. Build a slideshow video with bundled music

When the user asks for a video carousel after generating the shot images, create
a vertical MP4 with a track from `assets/music/`. Read
`references/music-library.md` before choosing. Do not use the selected reference
video's audio. Each `shot-*` image becomes one slide; short tracks loop and the
renderer trims them to the video duration:

```sh
node ${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/scripts/create-slideshow-video.js \
  --images-dir "outputs" \
  --audio "${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/assets/music/<track>.mp3" \
  --slide-seconds 2.5
```

The output is 1080x1920, 30 fps, H.264/AAC. Record the music filename and source
credit in the review manifest.

After rendering, present the MP4 and caption to the user for review. Stop there.
Do not upload, schedule, or publish until the user explicitly approves that
exact video and caption.

Immediately after a review video is rendered successfully, record its source in
the COS reproduction history so later scheduled runs cannot select it
again. Record a Douyin or TikTok source ID whenever available; use the canonical
source URL as the fallback identity. Do not record a candidate merely because it
was searched or downloaded—the entry means a reconstruction was actually
created:

```sh
node ${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/scripts/manage-reproduction-history.js \
  --record --platform douyin --source-id "<awemeId>" --source-url "<source URL>" \
  --author "<author>" --description "<description>" \
  --likes "<likes>" --duration "<seconds>"
```

The manifest is publicly readable so cloud tasks with upload-only COS credentials
can still perform deduplication. It contains source metadata and reconstruction
timestamps only; never write API keys, tokens, captions, customer data, or local
credential paths into it. If recording fails, report that deduplication is not
durable yet instead of claiming the task is fully recorded.

### 10. Optional Buffer scheduling

Use Buffer only after explicit review approval. A recurring task that generates a
draft must never cross this approval gate on its own. After approval, inspect the
finished asset again. The publisher can upload a local video to Tencent COS
bucket `codex-1306142582` in `ap-singapore`, obtain its stable public Tencent
HTTPS URL, and pass that URL to Buffer. Connect the destination accounts in
Buffer first. Use `--list-channels` to inspect the current destinations. Use
`--channels all` to discover and publish to every currently connected channel;
use explicit `service=<id>` entries only when publishing to a subset.

Test the COS destination without uploading:

```sh
node ${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/scripts/upload-to-cos.js \
  --file "${VIDEO_ASSET_LIBRARY:-$PWD/media-library}/generated-videos/<video>.mp4" \
  --dry-run
```

```sh
node ${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/scripts/publish-to-buffer.js \
  --list-channels
```

```sh
node ${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/scripts/publish-to-buffer.js \
  --video "${VIDEO_ASSET_LIBRARY:-$PWD/media-library}/generated-videos/<video>.mp4" \
  --caption "<English caption>" \
  --title "<Video title>" \
  --source-url "<reference URL>" --source-id "<reference ID>" \
  --music "<music filename>" --shot-count "<8-15>" \
  --overlay-style "white-black-outline" \
  --channels "all" \
  --date "<future ISO timestamp for 13:00 America/New_York>" \
  --dry-run
```

With `--video`, dry-run computes the COS URL without uploading; a real run uploads first and includes the COS object details in `buffer-meta.json`. Use `--video-url` when the media already has a public HTTPS URL. Omit `--dry-run` only after reviewing the targets and scheduled time.

Cross-channel scheduling has a strict invariant: one content item uses one explicit future ISO timestamp across every selected channel. Never rely on per-channel Buffer queue slots for a multi-channel publish. For a mixed Europe-and-US audience, choose the next appropriate calendar day at `13:00 America/New_York`, convert that local time to ISO, and pass it once with `--date`; the publisher applies the identical `dueAt` to all targets. In dry-run, verify that every target uses `customScheduled` and that all `dueAt` values are identical. When several approved videos are being scheduled, normally place them on successive days at the same shared window unless the user asks for a different cadence. The publisher rejects a multi-channel request without `--date` instead of silently falling back to separate queue times.

For YouTube, set `--youtube-category-id` when a category other than `22` (People & Blogs) is appropriate. The publisher rejects CJK captions in the Western-market workflow and writes a `buffer-meta.json` receipt after successful requests. Do not put API keys in commands or output logs. Buffer requires an automatic-publishing connection for each channel; personal Instagram accounts can only use notification publishing. After connecting a new service, run dry-run with `--channels all` and verify every target before publishing.

### 11. Post-publication performance feedback

After Buffer reports a post as sent and has had time to ingest metrics, read
[`references/post-publication-feedback.md`](references/post-publication-feedback.md)
and run:

```sh
node ${CODEX_HOME:-$HOME/.codex}/skills/video-shot-prompts/scripts/check-buffer-performance.js
```

`publish-to-buffer.js` stores durable receipts under
`${VIDEO_ASSET_LIBRARY:-$PWD/media-library}/buffer/receipts/` so the checker can
link each Buffer post to its source, music, shot count, caption, and overlay
style. The checker stores metric snapshots in `buffer/performance-history.json`
and writes a dated Markdown report under `buffer/reports/`.

When the checker finds new valid metrics, follow
[`references/notion-performance-reports.md`](references/notion-performance-reports.md)
and create a dated child page under the Notion page titled `视频表现报告`. Do not
create or update a report page when there are no new valid metrics. Store only
the sanitized report; never copy API keys, authentication details, local paths,
or full publishing receipts into Notion.

Use only metrics actually returned by Buffer. Its post metrics are experimental,
available only to personal workflows with a personal API key, and may lag the
social network by about 24 hours. Require at least three comparable sent posts
before treating relative exposure or engagement as a pattern. Feed supported
findings into the next draft's opening frame, overlay hook, pacing, source
blueprint, music choice, reveal, or posting time; keep variables that performed
well and change only the most plausible weak layer. Do not invent missing watch
time, conversions, demographics, or causal conclusions.

## Output Format

For a full analysis:

```text
### 镜头 1｜00:00-00:03｜中文标题
动作/画面：一句中文说明。

Prompt:
...

Negative prompt:
...

关键还原点：...
```

For a single follow-up shot:

```text
下一镜：中文标题

Prompt:
...

Negative prompt:
...

关键点：...
```

Default to English generation prompts with Chinese explanations. Match the user's requested prompt style and detail level. Mention the source video's actual aspect ratio and avoid adding text, logos, or watermarks unless explicitly requested.

## Quality Checks

Before answering, verify:

- shot order and timestamps match the resampled full-resolution frames, not only the overview contact sheet;
- each candidate shot has beginning, middle, and end evidence;
- every prompt describes one clear visual moment;
- a continuous take was split when the action or material state changed meaningfully;
- the prompt states the existing state, active change, material transition, and unfinished end state;
- material and subject state carry over between adjacent shots;
- the action is physically plausible and the support hand, tool appearance, angle, and contact point match the source;
- already completed anchor features such as eyes, nose, muzzle, cheeks, markings, and proportions are retained;
- camera orientation, composition, and surface match the source;
- phone-camera compression, motion blur, focus, and ordinary lighting are retained when visible;
- unfinished craft stages remain unfinished;
- the prompt does not substitute a different breed, material, or workflow;
- the negative prompt prioritizes stage, identity, material, action, and camera drift without overconstraining the image;
- vague filler has been replaced with concrete visible evidence wherever possible.
