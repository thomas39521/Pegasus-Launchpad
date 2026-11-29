# Pegasus UI Patch

This version preserves the uploaded Pegasus Launchpad application and refines the homepage to match the supplied visual reference:

- clear Pegasus fantasy-world hero background using `public/assets/pegasus-world.png`
- floating glass navigation
- compact glass metrics strip over the lower hero
- large token artwork area (~half of each token card)
- token artwork rendered with `object-fit: contain` so the artwork itself is not cropped
- blurred artwork backdrop keeps the card visually filled without cutting the source image
- spacious token-card body with graduation progress, metrics, and full-width action
- responsive 4/2/1 card layouts
- Next.js 16.4.6, React 19.3.1, React DOM 19.3.1, Wagmi 3.7.11, Viem 2.58.8

The source archive intentionally omits generated `.next` and `node_modules` directories. Run `npm install` at the repository root before development.
