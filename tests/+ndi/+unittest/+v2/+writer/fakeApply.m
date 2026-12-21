function fakeApply(store, writes)
%FAKEAPPLY Write a plan's WRITES into a fakeContext store, as a commit would.
%
%   ndi.unittest.v2.writer.fakeApply(STORE, WRITES): adds become version 1,
%   an update version BasedOn + 1 with its reason, a retraction the current
%   body with `retracted` true. See ndi.unittest.v2.writer.fakeContext.

for k = 1:numel(writes.adds)
    b = writes.adds{k};
    b.version = 1;
    store(b.id) = b;
end
for k = 1:numel(writes.updates)
    u = writes.updates(k);
    b = u.doc;
    b.version = u.BasedOn + 1;
    b.version_reason = u.Reason;
    store(b.id) = b;
end
for k = 1:numel(writes.retracts)
    r = writes.retracts(k);
    b = store(r.id);
    b.version = r.BasedOn + 1;
    b.version_reason = r.Reason;
    b.retracted = true;
    store(r.id) = b;
end
end
