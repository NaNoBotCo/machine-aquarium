# Machine Aquarium

The machines that came to motdang.net, drawn as fish in a tank: four real days replayed minute by minute, where the requests came from, and what their timing suggests.

https://nanobotco.github.io/machine-aquarium/

`index.html` is the page, the data and the flat tank, and works on its own. With WebGL2 the tank is drawn in three dimensions with Rive; with reduced motion, data saving on, or `?flat` in the address, it stays flat.

- `sea/sea.js`: the swimming, the camera, the turning specimen. The clock and the counts are the page's.
- `rive/`: the Rive project. `sea.as` draws, `shapes.as` builds the meshes, `sea.rml` is the file Rive reads.
- `tools/shaders/`: the shaders. `tools/shaders.sh` writes them to `rive/shaders/`; `tools/publish.sh` signs the file and puts it in `sea/`. It needs the Rive CLI, signed in.
- `sea/rive.js`, `sea/rive.wasm`, `sea/rive_fallback.wasm`: the Rive runtime, @rive-app/webgl2 2.59.0, MIT licence.

What is measured: the ground is 93 days by 24 hours of requests, for everyone or for the caller in focus; each fish's depth, tail, back fin, spine, gut and heart come from that caller's counts; the pieces at each feeder follow this hour's requests; gold lanterns are people, a seventh of the week's visits. Where a fish swims between its arrival and its feeder is drawn, not measured.
