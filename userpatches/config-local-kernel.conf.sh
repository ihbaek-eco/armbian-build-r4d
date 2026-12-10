# Sourced on the host and again inside the Docker build.
# The kernel checkout is outside build/, and the container runs as root.
# Git ignores safe.directory from the environment and from -c. It has to be in
# the global config of the process that runs git ls-remote.
#
# This checkout is a submodule, so kernel/.git is a gitfile whose git dir lives
# in the superproject. The container must see that directory too. Git 2.47
# still reports the resolved git dir in the "dubious ownership" message, but
# the exception that actually works is the gitfile path, kernel/.git.

mark_kernel_git_safe() {
	local dir="$1" existing
	existing="$(git config --global --get-all safe.directory 2>/dev/null || true)"
	grep -qxF "${dir}" <<< "${existing}" && return 0
	git config --global --add safe.directory "${dir}"
}

declare -g -a DOCKER_EXTRA_ARGS+=("--mount" "type=bind,source=${KERNELSOURCE},target=${KERNELSOURCE},readonly")
if [[ -f "${KERNELSOURCE}/.git" ]]; then
	gitdir_line="$(sed -n 's/^gitdir: //p' "${KERNELSOURCE}/.git")"
	gitdir_line="${gitdir_line//$'\r'/}"
	if [[ "${gitdir_line}" != /* ]]; then
		gitdir_line="$(cd "${KERNELSOURCE}" && realpath "${gitdir_line}")"
	fi
	if [[ "${gitdir_line}" != "${KERNELSOURCE}/.git" ]]; then
		declare -g -a DOCKER_EXTRA_ARGS+=("--mount" "type=bind,source=${gitdir_line},target=${gitdir_line},readonly")
	fi
fi
mark_kernel_git_safe "${KERNELSOURCE}"
mark_kernel_git_safe "${KERNELSOURCE}/.git"
