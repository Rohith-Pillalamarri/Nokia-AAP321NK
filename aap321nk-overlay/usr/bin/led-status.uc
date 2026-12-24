#!/usr/bin/ucode
'use strict';

import { readfile, writefile, access, popen } from 'fs';

const LEDS = [
	'red:lan',
	'green:power',
	'blue:wan',
	'white:power',
];

function set_led(name, val) {
	let base = '/sys/class/leds/' + name;
	if (!access(base, 'f'))
		return;
	try { writefile(base + '/trigger', 'none\n'); } catch (e) {}
	try { writefile(base + '/brightness', `${val}\n`); } catch (e) {}
}

function apply_color(color) {
	if (color == 'green') {
		set_led('red:lan', 0);
		set_led('green:power', 1);
		set_led('blue:wan', 0);
		set_led('white:power', 0);
	} else if (color == 'red') {
		set_led('red:lan', 1);
		set_led('green:power', 0);
		set_led('blue:wan', 0);
		set_led('white:power', 0);
	} else if (color == 'white') {
		set_led('red:lan', 0);
		set_led('green:power', 0);
		set_led('blue:wan', 0);
		set_led('white:power', 1);
	}
}

function cmd_ok(cmd) {
	let p = popen(cmd, 'r');
	if (!p)
		return false;
	p.read('all');
	return p.close() == 0;
}

function cmd_has_output(cmd) {
	let p = popen(cmd, 'r');
	if (!p)
		return false;
	let out = p.read('all') || '';
	p.close();
	return length(trim(out)) > 0;
}

function has_wan_input() {
	if (cmd_has_output('ip -4 route show default 2>/dev/null'))
		return true;

	let carrier = trim(readfile('/sys/class/net/wan/carrier') || '');
	if (carrier == '1')
		return true;

	if (cmd_has_output("ip -o link show 2>/dev/null | grep -E 'phy[0-9]+-sta[0-9]+.*state UP'"))
		return true;

	return false;
}

function has_internet() {
	return cmd_ok('ping -c 1 -W 2 1.1.1.1 >/dev/null 2>&1') ||
	       cmd_ok('ping -c 1 -W 2 8.8.8.8 >/dev/null 2>&1');
}

if (ARGV[0] == '--set' && ARGV[1]) {
	apply_color(ARGV[1]);
	exit(0);
}

let last_state = '';
while (true) {
	let state = 'white';
	if (has_wan_input())
		state = has_internet() ? 'green' : 'red';

	if (state != last_state) {
		apply_color(state);
		last_state = state;
	}
	sleep(15000);
}
