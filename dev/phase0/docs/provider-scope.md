# Provider evaluation and scope
Reviewed official provider documentation on 2026-12-11. Do not add subscriptions, credentials or a new provider integration merely to increase tool count. Existing working acquisition lanes cover static models, materials, rigged character and animation, and audio. Add other providers when a specific asset gap warrants it.

| Provider | Evidence and decision |
|---|---|
| ambientCG | Official CC0 license and asset API documentation: https://docs.ambientcg.com/license/ and https://docs.ambientcg.com/api/ . Suitable secondary material source. Defer dedicated downloader until a material gap; current Poly Haven pipeline is verified. |
| Blendkit (formerly BlenderKit) | Free library and CC0/royalty-free terms: https://www.blendkit.com/plans/pricing/ and https://www.blendkit.com/docs/licenses/ . Use only free, individually reviewed assets with suitable redistribution terms; no paid plan. Defer integration until specific need. |
| Sketchfab | Download API requires authenticated user and asset-specific license compliance: https://sketchfab.com/developers/download-api/downloading-models and https://sketchfab.com/terms . Defer OAuth, avoid editorial or unsuitable restricted assets. |
| Mixamo | Adobe FAQ https://helpx.adobe.com/creative-cloud/faq/mixamo-faq.html documents free access with Adobe ID and royalty-free use in projects. No authenticated automated download verified. Defer until needed animation gap; use supported manual intake if required. |
| Freesound | https://freesound.org/help/faq/ documents differing licenses and attribution. Defer API until actual sound gap; existing licensed packs suffice to validate processing. Per-file attribution and listening review before production. |
| fal | Optional AI asset service is not necessary for environment verification or human-directed art. No paid generation or activation without approval. Defer. |

All above decisions are scope evaluations, not proof of provider connectivity, download success or individual asset rights. No new service was activated. Production asset acquisition and approval remain Phase 4/5 responsibilities; technical environment signoff still requires actual outstanding coding-integration and evidence retention decisions.
