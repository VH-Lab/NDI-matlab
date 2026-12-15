function checkoutPin(repoDir, ref)
% CHECKOUTPIN - move a git clone to the version requirements.txt pins it to
%
%   checkoutPin(REPODIR, REF) checks out REF (a tag, commit or remote
%   branch: the part after '@' in the requirements.txt line) in the git
%   clone REPODIR, fetching it from the remote first if the clone does
%   not have it yet. The clone is left on that commit, not on a branch
%   ("detached HEAD"), so a later 'git pull' there does not move it off
%   the pinned version.
%
%   Edits to tracked files are stashed for the checkout and put back
%   afterwards, as pullRepo does; untracked files are left alone. If the
%   edits no longer apply cleanly they stay in 'git stash list' and a
%   warning says so. Commits you made on the clone's branch are not
%   lost: they stay on that branch.
%
%   Errors with ndi:update:install:pinFailed if REF cannot be found or
%   checked out (the stashed edits are put back first).

    arguments
        repoDir (1,1) string
        ref (1,1) string
    end

    [found, commit] = resolvePin(repoDir, ref);
    if ~found
        runGit(repoDir, "fetch --quiet --tags origin");
        [found, commit] = resolvePin(repoDir, ref);
    end
    if ~found
        error('ndi:update:install:pinFailed', ...
            'Could not find the pinned version ''%s'' for %s.', ref, repoDir);
    end

    [s, out] = runGit(repoDir, "status --porcelain --untracked-files=no");
    if s ~= 0
        error('ndi:update:install:pinFailed', ...
            'Could not read the git status of %s: %s', repoDir, out);
    end

    stashed = false;
    if strlength(out) > 0
        fprintf('Setting aside your changes in %s while it is updated...\n', repoDir);
        % 'git stash' also succeeds when it stashes nothing, and popping
        % then would restore an older, unrelated stash: compare the ref.
        [~, before] = runGit(repoDir, "rev-parse -q --verify refs/stash");
        [s, out] = runGit(repoDir, "stash");
        [~, after] = runGit(repoDir, "rev-parse -q --verify refs/stash");
        if s ~= 0
            error('ndi:update:install:pinFailed', ...
                'Could not set aside your changes in %s: %s', repoDir, out);
        end
        stashed = strlength(after) > 0 && after ~= before;
    end

    [s, checkoutOut] = runGit(repoDir, "checkout --quiet --detach " + commit);

    if stashed
        [ps, ~] = runGit(repoDir, "stash pop");
        if ps == 0
            fprintf('Your changes in %s were put back.\n', repoDir);
        else
            warning('ndi:update:install:stashNotRestored', ...
                ['Your changes in %s could not be put back cleanly after the ' ...
                 'update. They are still saved: see "git -C %s stash list", ' ...
                 'and use "git stash pop" there once any conflicts are resolved.'], ...
                repoDir, repoDir);
        end
    end

    if s ~= 0
        error('ndi:update:install:pinFailed', ...
            'Moving %s to the pinned version ''%s'' failed: %s', repoDir, ref, checkoutOut);
    end
end
