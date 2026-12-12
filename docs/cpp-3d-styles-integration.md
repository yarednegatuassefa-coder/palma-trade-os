# C++ 3D Styles — PALMA Integration

## Purpose and routing

Use [Peter Gostev's C++ 3D Styles library](https://github.com/petergpt/cpp-3d-styles) when a task explicitly requires a short film, cinematic product explainer, procedural 3D scene, or code-generated video. The library contains 630 reusable style recipes with example films and C++ source.

Before using it, read the upstream `AGENTS.md` and `skills/code-to-video-cpp/SKILL.md`. Also consult the portfolio [C++ visual production standard](https://github.com/yarednegatuassefa-coder/home/blob/feat/portfolio-cpp-visual-engine-standard/standards/portfolio-code-driven-visual-production.md) and [integration guide](https://github.com/yarednegatuassefa-coder/home/blob/feat/portfolio-cpp-visual-engine-standard/integrations/code-to-video-cpp/README.md).

This library is for video and moving scenes. It is not a default tool for ERP interface components, dashboards, icons, logos, charts, or ordinary web illustrations. Use HTML/CSS, SVG, canvas or conventional media assets where those are the better engineering choice.

## PALMA-specific constraints

- PALMA ERP delivery remains the immediate engineering priority. Do not interrupt ERP work or add visual-production dependencies to the application merely to experiment.
- Keep PALMA's corporate identity distinct from Cloud L and MMV. Use only approved PALMA brand assets and tokens; do not infer or invent brand rules.
- A film may describe only capabilities that are implemented and verified. Clearly label roadmap concepts and planned modules; never depict unfinished PALMA OS or ERP capabilities as operational.
- Do not expose company records, supplier/retailer identities, pricing, procurement evidence, financial records, credentials, internal approvals or other private data in prompts, renders or third-party services. Use synthetic examples.
- Rendering must be offline/build-time. Deliver optimized static MP4/WebM or image assets; do not make visitors run a C++ renderer or download a large runtime.
- No production deployment, publication, paid service, dependency installation, or change to business logic is authorized by this guide.

## Production sequence

1. State the intended audience, purpose, factual claims and deliverable before selecting a style.
2. Inspect a small number of relevant styles; do not download the full approximately 1.1 GB archive by default.
3. Recommend up to three styles and explain the strongest fit before committing to a direction.
4. Adapt the C++ source to the approved story and PALMA identity; do not copy a style blindly.
5. Render a low-resolution, short preview first. Test the hardest camera/motion/material beat before a full render.
6. Review factual accuracy, brand integrity, motion, visual artifacts, encoding, file size and playback on mobile/desktop.
7. Hand off the editable C++ source, build/render instructions, licence attribution where required, final media and review notes.

## Licensing and verification

The upstream repository states that its code, style recipes, skill and viewer are MIT-0 licensed, while original films and soundtracks have separate MIT licensing; third-party assets may have different terms. Verify the exact asset and licence before redistribution. Do not claim a render or visual QA passed until it has actually been built and inspected.
