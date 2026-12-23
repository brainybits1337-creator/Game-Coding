"""Prepares the web export for hosts that refuse .pck files, such as claude.ai pages.

Run after `godot --headless --export-release Web`. The game data moves into pack.json
and a small script in the page hands it to the engine.
"""
import base64
import json
import pathlib

WEB = pathlib.Path(__file__).resolve().parent.parent / "build" / "web"

LOADER = """<script>
{
	const load = window.fetch.bind(window);
	window.fetch = async (target, options) => {
		const address = String(target?.url ?? target);
		if (!address.endsWith("index.pck")) return load(target, options);
		const packed = (await (await load("pack.json")).json()).data;
		const bytes = Uint8Array.from(atob(packed), (letter) => letter.charCodeAt(0));
		return new Response(bytes, { headers: { "Content-Type": "application/octet-stream" } });
	};
}
</script>
</head>"""

pack = WEB / "index.pck"
page = WEB / "index.html"
html = page.read_text()
if "pack.json" in html:
    raise SystemExit("already packaged: export the game again first")
(WEB / "pack.json").write_text(json.dumps({"data": base64.b64encode(pack.read_bytes()).decode()}))
page.write_text(html.replace("</head>", LOADER, 1))
pack.unlink()
