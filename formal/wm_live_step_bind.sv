// The last step of the liveness chain on the real chip (ports only; see wm_live_step.sv).
bind wm_top wm_live_step #(.STEP(23)) u_live (.*);
