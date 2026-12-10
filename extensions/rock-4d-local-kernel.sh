# Apply uncommitted changes from a local KERNELSOURCE checkout onto the kernel
# worktree after Armbian resets it, and include those changes in the artifact
# version so the cached package is not reused.

function rock4d_local_kernel_dir() {
	local src="${KERNELSOURCE:-}"
	[[ "${src}" == file://* ]] && src="${src#file://}"
	[[ "${src}" == /* && -d "${src}" ]] || return 1
	GIT_OPTIONAL_LOCKS=0 git -C "${src}" rev-parse --is-inside-work-tree > /dev/null 2>&1 || return 1
	printf '%s\n' "${src}"
}

# Returns 0 when the checkout has tracked or untracked changes against HEAD.
function rock4d_local_kernel_is_dirty() {
	local src="$1" diff_rc
	GIT_OPTIONAL_LOCKS=0 git -C "${src}" diff --quiet --no-ext-diff HEAD
	diff_rc=$?
	if [[ "${diff_rc}" -gt 1 ]]; then
		exit_with_error "git diff failed in local kernel checkout" "${src}"
	fi
	[[ "${diff_rc}" -eq 1 ]] && return 0
	[[ -n "$(GIT_OPTIONAL_LOCKS=0 git -C "${src}" ls-files --others --exclude-standard)" ]]
}

function rock4d_local_kernel_dirty_hash() {
	local src="$1"
	{
		GIT_OPTIONAL_LOCKS=0 git -C "${src}" diff --binary --no-ext-diff HEAD
		GIT_OPTIONAL_LOCKS=0 git -C "${src}" ls-files --others --exclude-standard -z |
			while IFS= read -r -d '' path; do
				printf 'UNTRACKED %s\n' "${path}"
				GIT_OPTIONAL_LOCKS=0 git -C "${src}" hash-object -- "${path}"
			done
	} | sha256sum | awk '{print $1}'
}

function artifact_kernel_version_parts__rock4d_local_worktree() {
	local src full
	src="$(rock4d_local_kernel_dir)" || return 0
	rock4d_local_kernel_is_dirty "${src}" || return 0
	full="$(rock4d_local_kernel_dirty_hash "${src}")"
	artifact_version_parts["L"]="${full:0:4}"
	artifact_version_part_order+=("0085-L")
	display_alert "Local kernel worktree" "uncommitted changes included as L${full:0:4}" "info"
}

function kernel_post_patching__rock4d_apply_local_worktree() {
	local src diff_file path
	src="$(rock4d_local_kernel_dir)" || return 0
	rock4d_local_kernel_is_dirty "${src}" || return 0
	[[ -n "${kernel_work_dir}" && -d "${kernel_work_dir}" ]] || exit_with_error "kernel worktree is not ready for local changes" "${kernel_work_dir:-unset}"

	display_alert "Applying local kernel worktree" "${src} -> ${kernel_work_dir}" "info"
	diff_file="$(mktemp)"
	GIT_OPTIONAL_LOCKS=0 git -C "${src}" diff --binary --no-ext-diff HEAD > "${diff_file}"
	if [[ -s "${diff_file}" ]]; then
		git -C "${kernel_work_dir}" apply --whitespace=nowarn "${diff_file}" ||
			exit_with_error "Local kernel diff did not apply onto the patched tree" "${src}"
	fi
	rm -f "${diff_file}"

	while IFS= read -r -d '' path; do
		mkdir -p "${kernel_work_dir}/$(dirname "${path}")"
		cp -a "${src}/${path}" "${kernel_work_dir}/${path}"
	done < <(GIT_OPTIONAL_LOCKS=0 git -C "${src}" ls-files --others --exclude-standard -z)
}
