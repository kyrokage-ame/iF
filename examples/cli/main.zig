extern fn if_cli_main(argc: c_int, argv: [*][*:0]u8) c_int;

pub export fn main(argc: c_int, argv: [*][*:0]u8) c_int {
    return if_cli_main(argc, argv);
}
