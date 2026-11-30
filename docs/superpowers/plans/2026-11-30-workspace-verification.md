# Workspace checks on GitHub Actions

1. Commit the root workspace lockfile using the dependency versions already tested locally. Pin Flutter 3.41.3 in Actions, and use `flutter pub get --enforce-lockfile` in the clean checkout.
2. Add `bash scripts/verify.sh` for the four checks the agent hooks run today. Keep the hooks in place. Give each check a name and report failures with a nonzero exit status.
3. Add a generated-code mode for a clean checkout. Rebuild the core JSON serializers from scratch, check Git for modified, deleted, and new generated files, and report any drift. Run both modes in a verification-only branch-push workflow.
4. Verify clean and stale serializer cases in disposable checkouts, run the standalone checks locally, and complete the Dart quality review. Push the task branch from remote `main`, verify the Actions result for the reviewed commit, and merge the task changes into `main`. Existing local preview commits stay local. The existing Cloudflare Git integration can respond to branch or main pushes separately from this workflow.
