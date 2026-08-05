require("smear_cursor").setup({
	smear_between_buffers = true,
	smear_between_neighbor_lines = true,
	smear_to_cmd = false,
	smear_insert_mode = true,
	scroll_buffer_space = true,

	stiffness = 0.7,
	trailing_stiffness = 0.5,
	damping = 0.9,

	stiffness_insert_mode = 0.7,
	trailing_stiffness_insert_mode = 0.7,
	damping_insert_mode = 0.9,

	time_interval = 17,

	legacy_computing_symbols_support = false,
})
