# nsz releases. The source is private; these targets record how a release is produced.
#
#   make build   QORE_NS=/path/to/qore/lib/ns   build, sign and check dist/<VERSION>/
#   make draft                                  upload it as a draft GitHub release
#   make publish                                upload it as a published release
.PHONY: build draft publish
build:
	@scripts/build-release.sh
draft:
	@scripts/publish-release.sh
publish:
	@PUBLISH=1 scripts/publish-release.sh
