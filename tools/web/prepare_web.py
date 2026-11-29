"""Install the loading page and bounded download recovery on a Godot Web export."""
import argparse
import json
from pathlib import Path
import re
import shutil

TOOLS = Path(__file__).resolve().parent

def replace_once(text, before, after):
    if text.count(before) != 1:
        raise ValueError(f"Unexpected Godot loader near {before!r}")
    return text.replace(before, after)

def patch_loader(text):
    # The surrounding markers pin the generated 4.7.2 preloader without
    # modifying the embedded Emscripten runtime.
    start = text.index("\tfunction getTrackedResponse(response, load_status)")
    end = text.index("\tfunction retry(func, attempts = 1)", start)
    text = text[:start] + (TOOLS / "download-stream.js").read_text(encoding="utf-8").rstrip() + "\n\n" + text[end:]
    text = replace_once(text, "const DOWNLOAD_ATTEMPTS_MAX = 4;", "const DOWNLOAD_ATTEMPTS_MAX = 2;")
    text = replace_once(
        text,
        "return retry(loadFetch.bind(null, file, loadingFiles, fileSize, raw), DOWNLOAD_ATTEMPTS_MAX);",
        """return retry(loadFetch.bind(null, file, loadingFiles, fileSize, raw), DOWNLOAD_ATTEMPTS_MAX).catch(function (error) {
			loadingFiles[file].done = true;
			throw error;
		});""",
    )
    start = text.index("\t\t\t\tfunction doInit(promise) {")
    end = text.index("\t\t\t\tpreloader.setProgressFunc(this.config.onProgress);", start)
    text = text[:start] + text[end:]
    text = replace_once(
        text,
        "Config.prototype.getModuleConfig = function (loadPath, response) {",
        "Config.prototype.getModuleConfig = function (loadPath, response, onWasmError) {",
    )
    start = text.index("\t\t\t\tif (typeof (WebAssembly.instantiateStreaming) !== 'undefined') {")
    end = text.index("\t\t\t\tr = null;", start)
    text = text[:start] + """				const instantiate = typeof WebAssembly.instantiateStreaming === 'function'
					? WebAssembly.instantiateStreaming(r, imports)
					: r.arrayBuffer().then(buffer => WebAssembly.instantiate(buffer, imports));
				instantiate.then(done).catch(onWasmError);
""" + text[end:]
    return replace_once(
        text,
        "initPromise = doInit(loadPromise);",
        """initPromise = loadPromise.then(async function (response) {
					const wasm = new Response(response.body, { headers: { 'content-type': 'application/wasm' } });
					const module = await new Promise((resolve, reject) => {
						Godot(me.config.getModuleConfig(loadPath, wasm, reject)).then(resolve, reject);
					});
					await module['initFS'](me.config.persistentPaths);
					me.rtenv = module;
					if (me.config.unloadAfterInit) Engine.unload();
				});""",
    )

def prepare(build):
    entry = build / "index.html"
    engine = build / "index.js"
    html = entry.read_text(encoding="utf-8")
    match = re.search(r"^const GODOT_CONFIG = (\{[^\n]+\});$", html, re.MULTILINE)
    if not match or "const GODOT_THREADS_ENABLED = false;" not in html:
        raise ValueError("A single-threaded Godot Web export is required")
    config = json.loads(match[1])
    shell = (TOOLS / "shell.html").read_text(encoding="utf-8")
    loader = patch_loader(engine.read_text(encoding="utf-8"))
    engine.write_text(loader, encoding="utf-8", newline="\n")
    entry.write_text(replace_once(shell, "__GODOT_CONFIG__", json.dumps(config, separators=(",", ":"))), encoding="utf-8", newline="\n")
    shutil.copyfile(TOOLS / "index.start.js", build / "index.start.js")

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("build", type=Path)
    prepare(parser.parse_args().build)
