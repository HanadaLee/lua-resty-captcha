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

=== TEST 1: validate captcha options
--- main_config
env TEST_NGINX_CAPTCHA_ROOT;
--- config
location /t {
    content_by_lua_block {
        local captcha = require "resty.captcha"
        local cap = captcha.new()
        assert(not cap:font(""))
        assert(not cap:length(0))
        assert(not cap:length(1.5))
        assert(cap:length(256))
        assert(not cap:length(257))
        assert(not cap:alphabet(""))
        assert(not cap:bgcolor(256, 0, 0))
        assert(not cap:fgcolor(0, -1, 0))
        assert(not cap:scribble(-1))
        assert(cap:scribble(2048))
        assert(not cap:scribble(2049))
        assert(cap:scribble(nil))
        assert(cap:string("ABC"))
        assert(cap:font(os.getenv("TEST_NGINX_CAPTCHA_ROOT") .. "/examples/Vera.ttf"))
        assert(cap:generate())
        assert(cap:getStr() == "ABC")
        ngx.say("ok")
    }
}
--- request
GET /t
--- response_body
ok

=== TEST 2: reset explicit string and use alphabet
--- main_config
env TEST_NGINX_CAPTCHA_ROOT;
--- config
location /t {
    content_by_lua_block {
        local captcha = require "resty.captcha"
        local cap = captcha.new()
        assert(cap:font(os.getenv("TEST_NGINX_CAPTCHA_ROOT") .. "/examples/Vera.ttf"))
        assert(cap:string("fixed"))
        assert(cap:string(nil))
        assert(cap:length(4))
        assert(cap:alphabet("x"))
        assert(cap:generate())
        assert(cap:getStr() == "xxxx")
        ngx.say("ok")
    }
}
--- request
GET /t
--- response_body
ok
