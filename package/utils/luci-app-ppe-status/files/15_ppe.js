'use strict';
'require baseclass';
'require rpc';

var callGetFlows = rpc.declare({
	object: 'luci.ppe-status',
	method: 'getFlows'
});

function progressbar(value, max) {
	var pc = 100 * value / max;

	return E('div', {
		'class': 'cbi-progressbar',
		'title': '%d / %d (%.1f%%)'.format(value, max, pc)
	}, E('div', { 'style': 'width:%.2f%%'.format(pc) }));
}

return baseclass.extend({
	title: _('PPE Hardware Offload'),

	load: function() {
		return L.resolveDefault(callGetFlows(), {});
	},

	render: function(ppe) {
		/* Without content the section stays hidden. */
		if (!ppe || !ppe.available)
			return null;

		function row(label, value, secondLabel, secondValue) {
			var cells = [
				E('td', { 'class': 'td left', 'width': '33%' }, [ label ]),
				E('td', { 'class': 'td left', 'colspan': secondLabel ? 1 : 3 }, [ value ])
			];

			if (secondLabel) {
				cells.push(E('td', { 'class': 'td left', 'width': '33%' }, [ secondLabel ]));
				cells.push(E('td', { 'class': 'td left' }, [ secondValue ]));
			}

			return E('tr', { 'class': 'tr' }, cells);
		}

		return E('table', { 'class': 'table' }, ppe.bound ? [
			row(_('Flows in hardware'), progressbar(ppe.ipv4 + ppe.ipv6, ppe.size)),
			row(_('IPv4'), String(ppe.ipv4), _('IPv6'), String(ppe.ipv6)),
			row(_('TCP'), String(ppe.tcp), _('UDP'), String(ppe.udp))
		] : [
			row(_('Status'), _('Off'))
		]);
	}
});
