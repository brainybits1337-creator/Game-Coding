"""Prepares the web export for hosts that refuse .pck files, such as claude.ai pages.

Run after `godot --headless --export-release Web`. The game data moves into pack_1.json, pack_2.json and so on,
because such hosts also limit the size of a file. A small script in the page puts the parts together again.
"""
import base64
import json
import pathlib

WEB = pathlib.Path(__file__).resolve().parent.parent / "build" / "web"
# In base64 this is a little less than 27 MB.
PART = 20_000_000

LOADER = """<script>
{
	const load = window.fetch.bind(window);
	const part = async (number) => {
		const packed = (await (await load(`pack_${number}.json`)).json()).data;
		return Uint8Array.from(atob(packed), (letter) => letter.charCodeAt(0));
	};
	window.fetch = async (target, options) => {
		const address = String(target?.url ?? target);
		if (!address.endsWith("index.pck")) return load(target, options);
		const parts = await Promise.all(Array.from({ length: PARTS }, (_, i) => part(i + 1)));
		return new Response(new Blob(parts), { headers: { "Content-Type": "application/octet-stream" } });
	};
}
</script>
</head>"""

pack = WEB / "index.pck"
page = WEB / "index.html"
html = page.read_text()
if "pack_" in html:
    raise SystemExit("already packaged: export the game again first")
content = pack.read_bytes()
parts = [content[i:i + PART] for i in range(0, len(content), PART)]
for number, part in enumerate(parts, 1):
    (WEB / f"pack_{number}.json").write_text(json.dumps({"data": base64.b64encode(part).decode()}))
page.write_text(html.replace("</head>", LOADER.replace("PARTS", str(len(parts))), 1))
pack.unlink()
