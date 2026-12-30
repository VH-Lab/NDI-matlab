function diagT(label, t0)
%DIAGT Diagnostic only (not for merge): print the seconds since T0 under LABEL.
fprintf('[DIAG] %-40s %8.3f\n', label, toc(t0));
end
