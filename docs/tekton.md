# Tekton

Tekton runs build and deployment tasks as Kubernetes workloads. A typical flow accepts a Git webhook, checks the event, builds an image with BuildKit, and deploys the reviewed application configuration.

## Before you start

You need a working [Kubernetes](kubernetes.md) cluster, a container registry, and a source repository. Keep the platform installation in [Terraform](terraform.md), and define which repository owns each application's pipeline and deployment files.

Expose the dashboard on an internal route such as `https://ci.home.arpa`. If webhooks arrive from the internet, give the EventListener a separate public route through [Caddy](caddy.md) and Gateway API.

## From event to deployment

[![Tekton pipeline from exact-commit checkout to digest-pinned deployment, with read-only source copies and a release Lease](img/tekton-release-flow.svg)](img/tekton-release-flow.svg)

1. GitHub sends a webhook to the EventListener.
2. Interceptors validate the webhook signature and filter accepted events before a run can be created.
3. A TriggerBinding extracts values such as the repository and commit.
4. A TriggerTemplate uses those values to create a PipelineRun.
5. One checkout task fetches the configured repository with a patched Git executable, validates the requested commit against the release branch, and writes a source archive with its checksum.
6. Test, build, and deploy tasks mount the archive read-only. Each task checks the checksum and extracts its own working copy. Tests pass before the build publishes an image.
7. A per-application Lease serializes the final branch-tip check and deployment. The deployer applies the image by digest.

Configure event filters deliberately. A webhook arriving does not mean its branch or event should deploy.

## Objects you will encounter

| Object | Role |
| --- | --- |
| EventListener | Receives webhook events and connects them to triggers. |
| Interceptor | Validates, filters, or enriches the event before binding parameters. |
| TriggerBinding | Maps event fields to parameters. |
| TriggerTemplate | Defines the run resource created from those parameters. |
| Task | Defines steps for one unit of work, such as building an image. |
| Pipeline | Connects tasks and their dependencies. |
| PipelineRun | Records one execution, its inputs, and its results. |

The upstream [EventListener guide](https://tekton.dev/docs/triggers/eventlisteners/), [interceptor guide](https://tekton.dev/docs/triggers/interceptors/), and [binding reference](https://tekton.dev/docs/triggers/triggerbindings/) explain the event-processing configuration.

## Keep source and credentials isolated

A task-local `emptyDir` holds each consumer's extracted files. Use a separate per-run persistent volume claim to share the archive across pods. Delete the source claim when the run completes and retain the PipelineRun receipt for deduplication and audit.

Public repository checkout can run without authentication. For a private repository, give the Git step a short-lived read token scoped to that repository. Hand it off through a memory-backed volume and remove it after fetching. Keep the GitHub App key, registry credentials, and deployment identity scoped to the steps that need them.

Keep the Lease held if the outcome of an apply is unclear. Before clearing it, establish that the former deployer has stopped and reconcile any partial changes. Make the clear conditional on the Lease holder and version you inspected. [Kubernetes conditional updates](https://kubernetes.io/docs/reference/using-api/api-concepts/#updates-to-existing-resources)

## Validate the path

Use a controlled test commit. Confirm the intended event creates one run, each task succeeds, the expected image is pushed, and the application rollout and route checks pass. Test that invalid signatures and excluded events cannot trigger deployment.

For a storage-backed checkout, also check that a test can change its local files without changing the source used by the build. Exercise claim cleanup after a successful, failed, and cancelled run. Compare the published image digest with the build result and the deployed image, then verify the registry signature and provenance with the trusted signing key. Use server-side admission dry runs for scheduled jobs and mock outbound notifications in application tests.

Keep tokens, webhook secrets, registry credentials, and sensitive logs outside public documentation. Use the internal dashboard to inspect failures and publish only generalized troubleshooting lessons.
