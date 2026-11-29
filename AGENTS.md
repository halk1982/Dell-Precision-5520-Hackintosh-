# Project handoff

- Read [README.md](README.md) before proposing EFI changes. Start at **Current checkpoint** and use the owner’s latest Dell test result. Update that checkpoint when a result is verified or the test changes.
- Keep testing step by step. Make EFI changes on the external test media first, with a rollback. The cloud workspace can inspect and validate OpenCore artifacts. Confirm boot behavior from results on the physical Dell.
- Preserve the internal Monterey setup. Ask for explicit disk-specific approval before any erase or repartition of the external SSD or internal drive.
- Keep locally generated SMBIOS identity values, complete machine-specific configs and unredacted attachments out of GitHub. Use the published EFI ZIP as the baseline for working with OpenCore 1.0.8.
