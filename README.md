# Asgard

Asgard helps you define a company or a product before it is built. It is a product of
[Ouroboric](https://github.com/ouroboric-dev/ouroboric), beside [Yggdrasil](https://github.com/ouroboric-dev/yggdrasil),
the agentic factory. It turns an intent into a ready-to-build company or product (charter, brand, design system,
legal basics, roadmap, first design doc), and proves readiness with an honest assessment. The factory reads what
Asgard produces; each works without the other.

- [Product charter](docs/1-product/charter.md)
- [Readiness checklist](templates/readiness/checklist.md)
- [Company template](templates/company/): the umbrella every new company starts from, with a core and add-ons
  (Yggdrasil, open source, two or more founders). `scripts/new-company.sh` scaffolds it (step 1 of the kickstart).
- Kickstart process: [spec-driven development, tier 0](https://github.com/ouroboric-dev/ouroboric/blob/main/docs/4-ways-of-working/spec-driven-development.md#31-tier-0-kickstarting-a-company-or-a-product)

v0 (after Yggdrasil v0): templates, the readiness checklist and the documented manual kickstart.
Later: kickstart skills (in Havamal), scripts, and the `kickstart` graph on Odin.

## Contributing

Run `uvx pre-commit install` once after cloning, so `gitleaks` checks each commit for secrets.

## Licence

- **Code:** [AGPL-3.0](LICENSE). Anyone may use, change and share it. Anyone who distributes a
  changed version, or runs one as a service, must publish their source under the same licence.
- **Templates** (`templates/`, copied into the companies and products you start): [MIT](LICENSES/MIT.txt).
- **Documentation:** [CC BY 4.0](LICENSES/CC-BY-4.0.txt).
- **Names and logos** are not licensed: see
  [TRADEMARKS.md](https://github.com/ouroboric-dev/ouroboric/blob/main/TRADEMARKS.md).
- The file-by-file map is [REUSE.toml](REUSE.toml).

**What you build is yours.** Products you build with Ouroboric factories belong to you. Templates add
a "Built with Ouroboric" notice by default; please keep it, but you may remove it.
