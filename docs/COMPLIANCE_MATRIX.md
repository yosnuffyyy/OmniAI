# AltStore PAL release decisions

Preliminary review, 19 December 2026. OmniAI would be an app distributed through an existing marketplace. Marketplace operator authorization is outside this plan. No feature has distribution clearance.

## Module decisions

| Component | Proposed boundary | Evidence needed before PAL inclusion |
|---|---|---|
| OmniAI | Native app, direct provider connections, downloaded weights treated as data only | Public APIs, sandbox and data-flow review, model format restrictions, privacy and content protections, provider rights, honest metadata and regional review |
| OmniCode A | Bundled native file operations, staged changes and user-reviewed diffs | Demonstrate access scope, file handling, capability list and rollback. Review any interpreter or execution separately. |
| OmniCode B | Experimental build only | Review actual interpreted utilities, imported source, system interfaces, licenses, isolation and downloaded functionality. Compare WASI and userspace emulation independently. |
| OmniCode C | Experimental build only | Review emulator, guest kernel and image, package manager, executable downloads, disk isolation, resource limits and redistribution obligations component by component. |

Apple marks §§2.5.1 and 2.5.2 in its [review guidelines](https://developer.apple.com/app-store/review/guidelines/#software-requirements) as relevant to notarization. Public API use, containment and code that changes app functionality need early attention. Do not assume an educational exception or infer eligibility from another emulator. Recheck the full notarization subset against the exact build. Keep unresolved features physically absent from PAL. No hidden activation.

## Regional and submission checks

- **Brazil is the priority.** [Apple's Brazil announcement](https://developer.apple.com/news/?id=dhwadr2x) identifies iOS 26.5 as the introduction of alternative marketplace distribution there. Choose the app's deployment target independently. Reconfirm device and account eligibility, age safeguards, terms, fees, taxes, LGPD, consumer obligations and Portuguese disclosures before release.
- **EU and Japan.** [AltStore's developer guide](https://faq.altstore.io/developers/distribute-with-altstore-pal) lists these regions alongside Brazil. Verify current per-region OS, account, agreement and disclosure requirements separately. Leave availability unresolved until install and update tests.
- **Process.** Review membership, account agreements, identifiers, signing, provisioning, marketplace integration and notarization. Prepare the Alternative Distribution Package, static hosting, source JSON, accurate screenshots and support pages. Keep hosting separate from user data. Follow [PAL guidelines](https://faq.altstore.io/developers/app-guidelines) and [developer instructions](https://developer.altstore.io/).
- **Licenses.** Before adding libraries, tools, models or guest packages, record exact upstream revision, integrity, license, linking, modifications, attribution, corresponding source and redistribution rights. Generate a bill of materials and seek qualified review for unresolved obligations. Verify the production archive matches the reviewed inventory.

No agreement acceptance, payment, private upload, submission or publication is authorized by this planning review.
