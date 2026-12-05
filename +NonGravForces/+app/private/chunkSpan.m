function [idxE, idx, lead] = chunkSpan(first, last, c, carry)
%CHUNKSPAN The epochs of chunk c of a chunked evaluation: those it owns and those it evaluates.
%   [idxE, idx, lead] = chunkSpan(first, last, c, carry) returns idx = first(c):last(c), the epochs chunk c
%   owns, and idxE, the epochs it evaluates. With carry true (a transient thermal model whose walls carry
%   over from the previous chunk) the chunk starts ONE EPOCH EARLY, at the previous chunk's last epoch and
%   its temperatures, so the interval across the boundary is integrated as in one call; lead (logical) is
%   then true and the caller drops that first evaluated epoch. Index arithmetic only.
%   Used by app.forceBudget and app.densityInversion.
%
% Created 2026-12-05 by Claude Opus 5.5 (Anthropic).
lead = carry;
idxE = first(c) - lead:last(c);
idx = first(c):last(c);
end
