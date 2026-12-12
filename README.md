# Machine Aquarium

The machines that came to motdang.net, drawn as sea animals in a tank: six real days replayed minute by minute, where the requests came from, and what their timing suggests.

https://nanobotco.github.io/machine-aquarium/

`index.html` is the page, the data and the flat tank, and works on its own. With WebGL2 the tank is drawn in three dimensions with Rive; with reduced motion, data saving on, or `?flat` in the address, it stays flat.

- `sea/sea.js`: the swimming, the camera, the turning specimen. The clock and the counts are the page's.
- `rive/`: the Rive project. `sea.as` draws, `shapes.as` builds the fish and the feeders, `beasts.as` the crustaceans, turtle, octopus, nautilus and siphonophore, `sea.rml` is the file Rive reads.
- `tools/shaders/`: the shaders. `tools/shaders.sh` writes them to `rive/shaders/`; `tools/publish.sh` signs the file and puts it in `sea/`. It needs the Rive CLI, signed in.
- `sea/cast.webp`: the same bodies from the side, for the small pictures and the flat tank. `tools/cast.py` draws it.
- `sea/rive.js`, `sea/rive.wasm`, `sea/rive_fallback.wasm`: the Rive runtime, @rive-app/webgl2 2.59.0, MIT licence.

What is measured: the ground is 93 days by 24 hours of requests, for everyone or for the caller in focus; each body is built from its caller's counts; the pieces at each feeder follow this hour's requests; gold lanterns are people, a seventh of the week's visits. Where an animal goes between its arrival and its feeder is drawn, not measured.

| Caller | Animal |
|---|---|
| GPTBot | lobster |
| ClaudeBot | Christmas Island red crab |
| Bytespider | spider crab |
| meta-externalagent | decorator crab |
| Amazonbot | fiddler crab |
| Chrome string, no Chrome | hermit crab |
| Googlebot | green turtle |
| OAI-SearchBot | octopus |
| Applebot | nautilus |
| Data-centre browsers | siphonophore |
| ExaSearchBot | butterflyfish |
| SemrushBot | goatfish |
| headless | fish with no head |
| Everyone else | sardines, a shoal to a count of one |

| On the body | What it shows |
|---|---|
| Size | requests in 93 days; the sardines are not scaled |
| Bands, vertebrae, threads | the 93 days |
| Joints of legs and arms, shell-edge plates, tentacles, bells, back fin | the 24 hours, Chiang Mai time |
| Gut; the decorator crab's scraps | what it asked for |
| Claws, flippers, eyes, hood, float, tail fork | busiest minute against an average one |
| Claws up or folded | refused at search: asked for more, or stopped |
| Feelers, whiskers | robots.txt reads per request, log scale |
| Heart | requests this minute |
