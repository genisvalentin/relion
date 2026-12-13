"""Minimal JSON Schema (draft 2020-12 subset) validator and project schema registry.

Supported keywords: type (string or list, incl. "null" and "integer"), enum, const, required,
properties, additionalProperties (bool or schema), items, minItems, minimum, maximum, pattern,
$ref to "#/$defs/<name>". Enough for receipts and frontmatter; no dependency on jsonschema."""
import json, re
from pathlib import Path

SCHEMA_DIR = Path(__file__).resolve().parent / 'schemas'
_TYPES = {'object': dict, 'array': list, 'string': str, 'boolean': bool, 'null': type(None)}


def load(name):
    p = SCHEMA_DIR / (name if name.endswith('.json') else f'{name}.schema.json')
    return json.loads(p.read_text())


def available():
    return sorted(p.name.replace('.schema.json', '') for p in SCHEMA_DIR.glob('*.schema.json'))


def _is_type(v, t):
    if t == 'integer': return isinstance(v, int) and not isinstance(v, bool)
    if t == 'number': return isinstance(v, (int, float)) and not isinstance(v, bool)
    return isinstance(v, _TYPES[t])


def validate(instance, schema, root=None, path='$'):
    """Return a list of error strings (empty = valid)."""
    root = root or schema
    errs = []
    if '$ref' in schema:
        ref = schema['$ref']
        assert ref.startswith('#/$defs/'), ref
        return validate(instance, root['$defs'][ref[8:]], root, path)
    t = schema.get('type')
    if t is not None:
        ts = t if isinstance(t, list) else [t]
        if not any(_is_type(instance, x) for x in ts):
            return [f'{path}: expected {t}, got {type(instance).__name__}']
    if 'enum' in schema and instance not in schema['enum']:
        errs.append(f'{path}: {instance!r} not in {schema["enum"]}')
    if 'const' in schema and instance != schema['const']:
        errs.append(f'{path}: expected const {schema["const"]!r}')
    if isinstance(instance, (int, float)) and not isinstance(instance, bool):
        if 'minimum' in schema and instance < schema['minimum']: errs.append(f'{path}: {instance} < {schema["minimum"]}')
        if 'maximum' in schema and instance > schema['maximum']: errs.append(f'{path}: {instance} > {schema["maximum"]}')
    if isinstance(instance, str) and 'pattern' in schema and not re.search(schema['pattern'], instance):
        errs.append(f'{path}: {instance!r} does not match {schema["pattern"]}')
    if isinstance(instance, dict):
        for k in schema.get('required', []):
            if k not in instance: errs.append(f'{path}: missing required {k!r}')
        props = schema.get('properties', {})
        for k, v in instance.items():
            if k in props:
                errs += validate(v, props[k], root, f'{path}.{k}')
            else:
                ap = schema.get('additionalProperties', True)
                if ap is False: errs.append(f'{path}: unexpected property {k!r}')
                elif isinstance(ap, dict): errs += validate(v, ap, root, f'{path}.{k}')
    if isinstance(instance, list):
        if 'minItems' in schema and len(instance) < schema['minItems']: errs.append(f'{path}: fewer than {schema["minItems"]} items')
        if 'items' in schema:
            for i, v in enumerate(instance): errs += validate(v, schema['items'], root, f'{path}[{i}]')
    return errs


def check(instance, name):
    errs = validate(instance, load(name))
    if errs:
        raise ValueError(f'{name}: ' + '; '.join(errs[:10]))
    return instance
