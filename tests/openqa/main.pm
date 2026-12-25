use Mojo::Base -strict;
use testapi;
use autotest;

autotest::loadtest 'tests/boot_check.pm';

1;
