"""Is every ADMISSIBLE OPTION VALUE described where a user would look for it?

The schema (private/optionsSchemas.m, its "Allowed" rows) holds the authority for what each option accepts. This asks two
things of every value in it:
  1. is it named in optionSet.m's own help, so `help NonGravForces.optionSet` lists it; and
  2. is it named in the help of the UNIT that consumes it, which is where its meaning lives
     (drag.accommodation "sesam" is explained by kernel.accommodation, not by optionSet).
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PKG = os.path.join(ROOT, '+NonGravForces')

# which unit's help is expected to explain each family's values
CONSUMER = {
    'drag_density': '+env/density.m',
    'drag_wind': '+env/wind.m',
    'drag_gsi': '+kernel/gsiCoefficients.m',
    'drag_accommodation': '+kernel/accommodation.m',
    'srp_eclipse': '+env/eclipseFactor.m',
    'erp_backend': '+env/earthRadiance.m',
    'thermal_model': '+geom/thermalState.m',
    'geom_selfShadow': '+geom/selfShadow.m',
    'sun_source': '+env/radiationSources.m',
    'partials_method': 'Model.m',            # Model.partials selects it; kernel.partials is the analytic form itself
}


def main():
    src = open(os.path.join(PKG, 'private', 'optionsSchemas.m'), encoding='utf-8').read()
    pairs = []
    for fam, body in re.findall(r"^function S = schema(\w+)\(\)\n(.*?)(?=^function )", src, re.S | re.M):
        if fam not in ('Drag', 'Srp', 'Erp', 'Thermal', 'Torques', 'Geom', 'Sun', 'Series', 'Partials'):   # the model families only
            continue
        starts = [m for m in re.finditer(r'^    "(\w+)",', body, re.M)]
        for i, m in enumerate(starts):
            row = body[m.start():starts[i + 1].start() if i + 1 < len(starts) else len(body)]
            allowed = re.search(r'"Allowed",\s*\[([^\]]*)\]', row)
            if allowed:
                name = m.group(1)
                pairs.append((fam[0].lower() + fam[1:] + '_' + name[0].lower() + name[1:], allowed.group(1)))
    if len(pairs) < 8:
        print('could not find the "Allowed" rows of private/optionsSchemas.m')
        return 2
    front = open(os.path.join(PKG, 'optionSet.m'), encoding='utf-8').read()
    helptext = '\n'.join(l for l in front.splitlines() if l.lstrip().startswith('%'))

    findings = 0
    for key, raw in pairs:
        values = re.findall(r'"([^"]+)"', raw)
        missing_here = [v for v in values if not re.search(r'"%s"|\b%s\b' % (re.escape(v), re.escape(v)), helptext)]
        if missing_here:
            findings += 1
            print(f'optionSet.m help does not name {key} value(s): {", ".join(missing_here)}')
        rel = CONSUMER.get(key)
        if not rel:
            continue
        path = os.path.join(PKG, *rel.split('/'))
        if not os.path.isfile(path):
            print(f'  (consumer {rel} for {key} not found)')
            continue
        csrc = open(path, encoding='utf-8').read()
        chelp = '\n'.join(l for l in csrc.splitlines() if l.lstrip().startswith('%'))
        # "none" means the consuming unit is NOT CALLED at all, so its own help has no reason to
        # name it -- erp.backend "none" is handled by radiationSources, not by earthRadiance.
        missing_there = [v for v in values
                         if v != 'none' and not re.search(r'\b%s\b' % re.escape(v), chelp)]
        if missing_there:
            findings += 1
            print(f'{rel} help does not explain {key} value(s): {", ".join(missing_there)}')

    print(f'\n{findings} finding(s) over {len(pairs)} option families')
    return 1 if findings else 0


if __name__ == '__main__':
    sys.exit(main())
