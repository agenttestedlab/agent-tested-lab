import datetime
import json
import os
import re
import shutil
import xml.etree.ElementTree as ET
import requests

CHANNEL_ID = "UCRCV1J-dvQ7Gko4dAy4Dd7Q"
RSS_URL = f"https://www.youtube.com/feeds/videos.xml?channel_id={CHANNEL_ID}"
EPISODES_PATH = "docs/episodes.json"
GODOT_COPY_PATH = "godot_project/data/episodes.json"
GEMINI_API_KEY = os.environ.get("GEMINI_API_KEY", "").strip()
GEMINI_MODEL = "gemini-2.0-flash"


def slugify(text: str) -> str:
    s = re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")
    return s[:40] or "experiment"


def fetch_rss_entries():
    import time
    headers = {"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36"}
    last_err = None
    for attempt in range(5):
        try:
            r = requests.get(RSS_URL, timeout=20, headers=headers)
            r.raise_for_status()
            break
        except Exception as e:
            last_err = e
            if attempt == 4:
                print(f"RSS unavailable after retries ({e}); keeping existing episodes, exiting clean.")
                return []
            time.sleep(5 * (attempt + 1))
    root = ET.fromstring(r.text)
    ns = {
        "atom": "http://www.w3.org/2005/Atom",
        "yt": "http://www.youtube.com/xml/schemas/2015",
    }
    entries = []
    for entry in root.findall("atom:entry", ns):
        vid = entry.findtext("yt:videoId", default="", namespaces=ns)
        title = entry.findtext("atom:title", default="", namespaces=ns)
        link_el = entry.find("atom:link", ns)
        url = link_el.attrib.get("href", f"https://www.youtube.com/shorts/{vid}") if link_el is not None else f"https://www.youtube.com/shorts/{vid}"
        if vid and title:
            entries.append({"video_id": vid, "title": title, "url": url})
    return entries


def get_transcript_text(video_id: str) -> str:
    try:
        from youtube_transcript_api import YouTubeTranscriptApi
        if hasattr(YouTubeTranscriptApi, "get_transcript"):  # <=0.6 API
            parts = YouTubeTranscriptApi.get_transcript(video_id)
            return " ".join(p.get("text", "") for p in parts)[:4000]
        fetched = YouTubeTranscriptApi().fetch(video_id)  # >=1.0 API
        return " ".join(s.text for s in fetched)[:4000]
    except Exception:
        return ""


def build_pack_with_gemini(entry, transcript: str):
    if not GEMINI_API_KEY:
        return None
    prompt = f"""Convert this @AgentTestedLab YouTube Short into a single JSON object for an interactive arcade physics game.
Return ONLY valid JSON with these exact keys:
- id (lowercase slug string)
- video_id ("{entry['video_id']}")
- template (one of: "penny", "bridge", "lights", "chargers", "microwave", "earth", "plane", "car", "snow", "workshop", "quiz")
- icon (one single emoji)
- category (short 1-2 word label, e.g. "Physics", "Electrical", "Structures")
- title (concise title)
- short_title (2 words max)
- summary (1 short sentence teasing the test)
- video_url ("{entry['url']}")
- choices (array of exactly 2 short prediction strings)
- correct_index (0 or 1)
- verdict_title (short punchy verdict)
- verdict_text (1-2 grounded sentences strictly from the transcript)
- stats (array of 3 short metric chips)

Video Title: {entry['title']}
Transcript: {transcript or '(no transcript available; infer cautiously from title only)'}
"""
    # API key goes in a header, never in the URL query string (URLs get logged).
    endpoint = f"https://generativelanguage.googleapis.com/v1beta/models/{GEMINI_MODEL}:generateContent"
    resp = requests.post(
        endpoint,
        headers={"x-goog-api-key": GEMINI_API_KEY},
        json={
            "contents": [{"parts": [{"text": prompt}]}],
            "generationConfig": {"responseMimeType": "application/json"},
        },
        timeout=30,
    )
    resp.raise_for_status()
    data = resp.json()
    raw_text = data["candidates"][0]["content"]["parts"][0]["text"]
    pack = json.loads(raw_text)
    pack["video_id"] = entry["video_id"]
    pack["video_url"] = entry["url"]
    return validate_pack(pack, entry)


REQUIRED_STR = ["id", "template", "icon", "category", "title", "short_title",
                "summary", "verdict_title", "verdict_text"]
TEMPLATES = {"penny", "bridge", "lights", "chargers", "microwave", "earth", "plane", "car", "snow", "workshop", "quiz"}


def validate_pack(pack, entry):
    """Schema-check Gemini output; raise ValueError so caller falls back
    instead of publishing a malformed pack that breaks every player's feed."""
    if not isinstance(pack, dict):
        raise ValueError("pack is not an object")
    for k in REQUIRED_STR:
        if not isinstance(pack.get(k), str) or not pack[k].strip():
            raise ValueError(f"pack missing/invalid {k}")
    if pack["template"] not in TEMPLATES:
        pack["template"] = "quiz"
    choices = pack.get("choices")
    if not (isinstance(choices, list) and len(choices) == 2
            and all(isinstance(c, str) and c.strip() for c in choices)):
        raise ValueError("choices must be 2 non-empty strings")
    if pack.get("correct_index") not in (0, 1):
        raise ValueError("correct_index must be 0 or 1")
    stats = pack.get("stats")
    if not (isinstance(stats, list) and len(stats) == 3
            and all(isinstance(s, str) for s in stats)):
        pack["stats"] = ["Auto-synced", "@AgentTestedLab", "Daily Test"]
    pack["id"] = slugify(pack["id"])
    pack["video_id"] = entry["video_id"]
    pack["video_url"] = entry["url"]  # never trust a model-supplied URL
    return pack


def fallback_pack(entry):
    return {
        "id": slugify(entry["title"]),
        "video_id": entry["video_id"],
        "template": "quiz",
        "icon": "🧪",
        "category": "New Short",
        "title": entry["title"].replace("#Shorts", "").strip(),
        "short_title": "New Test",
        "summary": "Fresh experiment synced automatically from @AgentTestedLab!",
        "video_url": entry["url"],
        "choices": ["Holds up / Safe", "Fails / Breaks first"],
        "correct_index": 0,
        "verdict_title": "Watch the Short to check the physics!",
        "verdict_text": "Watch the Short for the full science, then run the level again.",
        "stats": ["Auto-synced", "@AgentTestedLab", "Daily Test"],
    }


ARCH_MAP = [
    (("plane", "aircraft", "cabin", "flight"), "rooftop", "falling-drop", "falling", "wind", "CABIN PRESSURE", "star"),
    (("oil", "engine", "car"), "highway", "cable-climb", "heat", "heat", "ENGINE HEAT", "oil"),
    (("lightning",), "highway", "storm-highway", "bolts", "bolt", "LIGHTNING", "charge"),
    (("bridge",), "bridge", "cable-span", "swing", "snap", "CABLE STRESS", "wire"),
    (("gingerbread",), "house", "cookie-crumble", "crumble", "sparks", "SNOW LOAD", "cookie"),
    (("microwave", "fork"), "house", "turntable", "rotate", "sparks", "SPARKS", "spark"),
    (("charger",), "rooftop", "cable-climb", "heat", "sparks", "HEAT", "charge"),
    (("christmas", "lights"), "house", "wire-run", "breaker", "sparks", "OVERLOAD", "bulb"),
]

def embedded_spec(pack, order):
    """Level spec shipped inside episode pack; game prefers it over auto-spec."""
    title = pack.get("title", "").lower()
    setting, arch, mech, hazard, label, collect = "rooftop", "vertical-drop", "wind", "wind", "AIR DRAG", "star"
    for keys, st, ar, me, hz, lb, co in ARCH_MAP:
        if any(k in title for k in keys):
            setting, arch, mech, hazard, label, collect = st, ar, me, hz, lb, co
            break
    ci = pack.get("correct_index", 0)
    return {"episode_id": pack["id"], "archetype": arch, "mechanic": mech,
            "seed": 1000 + order, "setting": setting,
            "theme": {"sky": "#8EC9E8", "far": "#7C8DA6", "platform": "#3B4756",
                      "platform_top": "#E85D26", "accent": "#F2C230", "ink": "#22262B"},
            "collectible": {"name": collect, "color": "#F2C230"},
            "hazard": {"type": hazard, "label": label, "strength": 260 if hazard == "wind" else 1},
            "question": pack.get("summary", pack.get("title", "What happens?")),
            "choices": [str(c).upper() for c in pack.get("choices", ["YES", "NO"])][:2],
            "correct_index": ci, "correct_route": "upper" if order % 2 == 0 else "lower",
            "verdict_title": pack.get("verdict_title", ""), "verdict_text": pack.get("verdict_text", ""),
            "wrong_consequence": "That path was the wrong prediction - head back and take the other route.",
            "signs": ["NEW TEST SITE", "CHOOSE YOUR PATH = YOUR PREDICTION"],
            "segments": 8, "difficulty": 2, "order": order, "world": order // 3,
            "final_test": order % 3 == 2}

def main():
    with open(EPISODES_PATH, "r", encoding="utf-8") as f:
        catalog = json.load(f)

    existing_ids = {ep.get("video_id") for ep in catalog.get("episodes", [])}
    entries = fetch_rss_entries()
    added = 0

    for entry in reversed(entries):
        if entry["video_id"] in existing_ids:
            continue
        transcript = get_transcript_text(entry["video_id"])
        pack = None
        try:
            pack = build_pack_with_gemini(entry, transcript)
        except Exception as e:
            print(f"Gemini parse failed for {entry['video_id']}: {e}")
        if not pack:
            pack = fallback_pack(entry)
        # unique slug (FeedSync dedupes by id; collision would drop episode)
        used = {ep.get("id") for ep in catalog.get("episodes", [])}
        base_id, n = pack["id"], 2
        while pack["id"] in used:
            pack["id"] = f"{base_id}-{n}"; n += 1
        pack["spec"] = embedded_spec(pack, len(catalog.get("episodes", [])))
        catalog["episodes"].append(pack)
        existing_ids.add(entry["video_id"])
        added += 1
        print(f"Added: {pack['title']} ({entry['video_id']})")

    if added > 0:
        catalog["updated_at"] = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        with open(EPISODES_PATH, "w", encoding="utf-8") as f:
            json.dump(catalog, f, indent=2, ensure_ascii=False)
            f.write("\n")
        shutil.copyfile(EPISODES_PATH, GODOT_COPY_PATH)
    print(f"Done. Added {added} new experiment(s).")


if __name__ == "__main__":
    main()
