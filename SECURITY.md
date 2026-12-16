# Security policy

## Reporting a vulnerability

Please report security problems privately, not in a public issue.

- Preferred: open the **Security** tab of this repository and choose **Report a vulnerability**.
- Otherwise: send me a message at https://www.linkedin.com/in/aditya12t.

Include what you found, how to reproduce it, and the impact you expect. I aim to reply within 7 days.

## Scope

This is a portfolio project. It holds no real
customer data, credentials or secrets. Any secrets must come from environment variables or a secrets manager, never from the repository.

## How this repository is protected

- CI runs `terraform fmt`, `validate` and `test` on every pull request. (CodeQL does not support Terraform.)
- Dependabot checks the Terraform AWS provider and GitHub Actions for updates.
- Secret scanning with push protection blocks committed credentials.
- Workflows run with read-only repository permissions.
