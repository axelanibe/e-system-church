// Tests purs invitations de groupe, sans base.
import assert from 'node:assert';
import { readFileSync } from 'node:fs';
import { codeInvitationDepuisOctets, codeInvitationValide, validerInvitation, TABLE_GROUPE } from './dist/invitations_groupe.js';
const code = codeInvitationDepuisOctets(new Uint8Array([1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16]));
assert.match(code, /^ESC-G-[A-Z0-9]{8}$/);
assert.equal(codeInvitationValide(code), true);
assert.equal(codeInvitationValide('ESC-F-1234'), false);
assert.equal(validerInvitation({type_groupe:'tribu', nom_groupe:'Tribu Juda'}), null);
assert.ok(validerInvitation({type_groupe:'autre', nom_groupe:'Xx'}));
assert.equal(TABLE_GROUPE.departement, 'departements');
assert.equal(TABLE_GROUPE.cellule, 'cellules');
const routes = readFileSync(new URL('./src/routes/invitations_groupe.ts', import.meta.url), 'utf8');
assert.match(routes, /church_id = \$2/);
assert.match(routes, /resoudre/);
const auth = readFileSync(new URL('./src/auth.ts', import.meta.url), 'utf8');
assert.match(auth, /membre_tribus/);
assert.match(auth, /invitation_code/);
console.log('finition invitations groupe : OK');
