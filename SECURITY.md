# Security and research data

Report suspected credential exposure, exploitable security bugs or confidential-data leakage privately. Use GitHub private vulnerability reporting if the repository offers it; otherwise ask the maintainer for a private channel **without posting exploit/data details**. Do not publish secrets in an issue while trying to obtain help.

- Use least-privilege credentials stored outside the checkout. Never commit tokens, SSH private keys, passwords, cloud credentials or user data, and never ask someone to paste them into an issue.
- Treat PR code, build scripts, datasets, checkpoints and downloaded tools as untrusted. Review before running; isolate fork PRs from credentials, production datasets and shared privileged/self-hosted runners. Do not combine `pull_request_target`, untrusted checkout/execution and secrets.
- Download fixtures only from authorized sources; verify manifests/hashes and input formats. Upstream public availability does not grant redistribution rights for all derived masks or privately supplied data.
- Preserve the project's [license](LICENSE), third-party notices and applicable data terms. New dependencies need a concrete justification, compatible terms and maintainer review.
- Redact confidential paths/hostnames and personal data in public evidence with a documented mapping. Do not redact scientific parameters or invent substitute measurements.
- If a secret is exposed, stop further publication, notify the maintainer, revoke/rotate it and assess affected artifacts. Deleting a visible line does not remove it from Git history or caches; history rewriting requires a coordinated maintainer decision, not an agent's force-push.

Performance bugs, correctness regressions and ordinary build failures belong in the public bug template with a minimal authorized reproduction, exact revisions and honest coverage.
