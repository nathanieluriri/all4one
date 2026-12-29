"""Stores a model's float32 weights as float16 (or int8 with a scale) behind a Cast.

onnxruntime folds the Cast when it loads the model, so it still runs as plain float32.
"""
import sys, numpy as np, onnx
from onnx import numpy_helper as nh, helper as h, TensorProto as T
src, out, mode = sys.argv[1], sys.argv[2], sys.argv[3]
m = onnx.load(src); g = m.graph
uses = {}
for n in g.node:
    for i, x in enumerate(n.input): uses.setdefault(x, []).append((n.op_type, i))
new, keep, small, n16, n8 = [], [], 0, 0, 0
for t in g.initializer:
    a = nh.to_array(t)
    ops = {o for o, _ in uses.get(t.name, [])}
    if t.data_type != T.FLOAT or a.size < 512:
        keep.append(t); small += a.nbytes; continue
    if mode == 'int8' and a.ndim >= 2 and ops <= {'MatMul', 'Gemm', 'LSTM', 'Gather', 'Conv'} and a.size > 20000:
        ax = {'MatMul': a.ndim - 1, 'Gemm': 0, 'LSTM': 1, 'Gather': 0, 'Conv': 0}[next(iter(ops))]
        red = tuple(i for i in range(a.ndim) if i != ax)
        s = np.maximum(np.abs(a).max(axis=red, keepdims=True), 1e-9).astype(np.float32) / 127
        q = np.clip(np.round(a / s), -127, 127).astype(np.int8)
        keep += [nh.from_array(q, t.name + '_q'), nh.from_array(s, t.name + '_s')]
        new += [h.make_node('Cast', [t.name + '_q'], [t.name + '_f'], to=T.FLOAT, name='c_' + t.name), h.make_node('Mul', [t.name + '_f', t.name + '_s'], [t.name], name='m_' + t.name)]
        n8 += a.size
    else:
        if np.abs(a).max() > 65000: keep.append(t); continue
        keep.append(nh.from_array(a.astype(np.float16), t.name + '_h'))
        new.append(h.make_node('Cast', [t.name + '_h'], [t.name], to=T.FLOAT, name='c_' + t.name)); n16 += a.size
nodes = new + list(g.node)
del g.initializer[:]; g.initializer.extend(keep); del g.node[:]; g.node.extend(nodes)
onnx.save(m, out)
import os
print(mode, 'half', n16, 'eight', n8, 'untouched bytes', small, 'file MB', round(os.path.getsize(out) / 1e6, 1))
