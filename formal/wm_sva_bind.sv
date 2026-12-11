// wm_sva_bind.sv - Attaches the protocol checker to wm_top for VC Formal.
// The checker sees only the ports of wm_top (B.3): .* connects each checker input to the
// wm_top port of the same name. Compile with +define+WM_FORMAL so the assumptions and the
// liveness property are included.
bind wm_top wm_sva u_sva (.*);
