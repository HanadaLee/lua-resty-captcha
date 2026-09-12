use strict;
use warnings;
BEGIN {
    use Cwd qw(abs_path getcwd);
    my $root = abs_path(getcwd());
    $ENV{TEST_NGINX_CAPTCHA_ROOT} = $root;
    my $gd_root = $ENV{TEST_NGINX_GD_ROOT} || "$root/../lua-resty-gd";
    $ENV{TEST_NGINX_RESTY_LUALIB} = "$root/lib;$gd_root/lib";
    my $lua_root = $root;
    $lua_root =~ s/\\/\\\\/g;
    $lua_root =~ s/"/\\"/g;
    $gd_root =~ s/\\/\\\\/g;
    $gd_root =~ s/"/\\"/g;
    $ENV{TEST_NGINX_INIT_BY_LUA} =
        qq{package.path = "$lua_root/lib/?.lua;$lua_root/lib/?/init.lua;$gd_root/lib/?.lua;$gd_root/lib/?/init.lua;" .. package.path};
}
use Test::Nginx::Socket::Lua;

repeat_each(1);
plan tests => repeat_each() * blocks() * 2;
no_long_string();
run_tests();

__DATA__

=== TEST 1: regenerate after changing options
--- main_config
env TEST_NGINX_CAPTCHA_ROOT;
--- config
location /t {
    content_by_lua_block {
        local captcha = require "resty.captcha"
        local cap = captcha.new()
        assert(cap:font(os.getenv("TEST_NGINX_CAPTCHA_ROOT") .. "/examples/Vera.ttf"))
        assert(cap:string("A"))
        assert(cap:generate())
        local x, y = cap.im:sizeXY()
        assert(x == 40 and y == 45 and cap:getStr() == "A")
        assert(cap:string("ABCD"))
        local png, err = cap:pngStr()
        assert(png and not err)
        x, y = cap.im:sizeXY()
        assert(x == 160 and y == 45 and cap:getStr() == "ABCD")
        ngx.say("ok")
    }
}
--- request
GET /t
--- response_body
ok

=== TEST 2: write JPEG and return text
--- main_config
env TEST_NGINX_CAPTCHA_ROOT;
--- config
location /t {
    content_by_lua_block {
        local captcha = require "resty.captcha"
        local cap = captcha.new()
        local root = os.getenv("TEST_NGINX_CAPTCHA_ROOT")
        assert(cap:font(root .. "/examples/Vera.ttf"))
        assert(cap:string("FILE"))
        local outfile = root .. "/t/captcha-output.jpg"
        local text, err = cap:write(outfile, 80)
        assert(text == "FILE", err)
        local f = assert(io.open(outfile, "rb"))
        local data = f:read("*a")
        assert(f:close())
        assert(os.remove(outfile))
        assert(data:sub(1, 2) == "\255\216" and data:sub(-2) == "\255\217")
        ngx.say("ok")
    }
}
--- request
GET /t
--- response_body
ok
