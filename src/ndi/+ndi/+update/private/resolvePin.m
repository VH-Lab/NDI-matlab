function [found, commit] = resolvePin(repoDir, ref)
% RESOLVEPIN - the commit that a pinned version names in a git clone
%
%   [FOUND, COMMIT] = resolvePin(REPODIR, REF) looks up REF, the part
%   after '@' in a requirements.txt line such as
%   https://github.com/owner/repo@v1.2.0, in the git clone REPODIR. REF
%   can be a tag, a commit, or a branch of the remote. FOUND is true if
%   the clone knows it, and COMMIT is then its full commit hash. A tag
%   is looked for first, then a branch of the remote, then anything else
%   git understands (a commit hash). Nothing is fetched here.

    arguments
        repoDir (1,1) string
        ref (1,1) string
    end

    found = false;
    commit = "";
    for candidate = ["refs/tags/" + ref, "refs/remotes/origin/" + ref, ref]
        [s, out] = runGit(repoDir, "rev-parse --verify --quiet """ + candidate + "^{commit}""");
        if s == 0 && strlength(out) > 0
            found = true;
            commit = out;
            return
        end
    end
end
