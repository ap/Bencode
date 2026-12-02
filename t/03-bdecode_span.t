use strict;
use warnings;

use Test::More tests => 22;
use Bencode qw( bdecode bdecode_span );

sub span_ok {
	my ( $frozen, $offset, $end, $name ) = @_;
	local $Test::Builder::Level = $Test::Builder::Level + 1;
	is bdecode_span( $frozen, $offset ), $end, $name;
}

sub error_ok {
	my ( $args, $error_rx, $kind_of_brokenness ) = @_;
	local $@;
	eval { bdecode_span @$args };
	local $Test::Builder::Level = $Test::Builder::Level + 1;
	like $@, $error_rx, "reject $kind_of_brokenness";
}

span_ok 'i4e',                     0, 3,  'integer';
span_ok '10:1234567890',           0, 13, 'string';
span_ok 'll5:Alice3:Bobeli2ei3eee', 0, 24, 'nested lists';
span_ok 'd3:agei25e4:eyes4:bluee', 0, 23, 'dict';
span_ok '0:0:',                    0, 2,  'first of two items, ignoring the second';
span_ok '0:0:',                    2, 4,  'second of two items';
span_ok 'i6easd',                  0, 3,  'item followed by garbage';
span_ok 'd3:agei25e4:eyes4:bluee', 1, 6,  'dict key';
span_ok 'd3:agei25e4:eyes4:bluee', 6, 10, 'dict value';

error_ok [ 'i03e', 0 ]          => qr/\Amalformed integer data at 1\b/, 'malformed item';
error_ok [ 'xxi03e', 2 ]        => qr/\Amalformed integer data at 3\b/, 'malformed item, at its offset in the data';
error_ok [ 'l0:', 0 ]           => qr/\Aunexpected end of data at 3\b/, 'unclosed list';
error_ok [ 'i1e', 3 ]           => qr/\Aunexpected end of data at 3\b/, 'offset at the end of the data';
error_ok [ 'i1e', 4 ]           => qr/\Aoffset out of range\b/,         'offset past the end of the data';
error_ok [ 'i1e', -1 ]          => qr/\Aoffset out of range\b/,         'negative offset';
error_ok [ 'i1e', undef ]       => qr/\Aoffset out of range\b/,         'missing offset';
error_ok [ 'd1:b0:1:a0:e', 0 ]  => qr/\Adict key not in sort order at 9\b/, 'missorted keys';
error_ok [ 'ld1:a0:ee', 0, 0, 1 ] => qr/\Anesting depth exceeded at 2\b/, 'nesting deeper than max_depth';

is bdecode_span( 'd1:b0:1:a0:e', 0, 1 ), 12, 'accept missorted keys when decoding leniently';

{
	local $_ = 'unchanged';
	bdecode_span 'i1e', 0;
	is $_, 'unchanged', 'leave $_ of the caller alone';
}

# The value of "info" as written, which encoding the decoded value again does
# not give back, because bencode() sorts the keys.
my $info    = 'd4:name1:x6:lengthi1ee';
my $torrent = "d8:announce3:url4:info${info}e";
my ( $pos, $found ) = 1;
while ( substr( $torrent, $pos, 1 ) ne 'e' ) {
	my $key_end   = bdecode_span $torrent, $pos;
	my $value_end = bdecode_span $torrent, $key_end, 1;
	if ( 'info' eq bdecode substr $torrent, $pos, $key_end - $pos ) {
		$found = substr $torrent, $key_end, $value_end - $key_end;
		last;
	}
	$pos = $value_end;
}
is $found, $info, 'find the bytes of a dict value with missorted keys, as written';
isnt Bencode::bencode( bdecode( $torrent, 1 )->{'info'} ), $info, 'which bdecode and bencode do not give back';
