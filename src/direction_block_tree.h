#ifndef RELION_DIRECTION_BLOCK_TREE_H
#define RELION_DIRECTION_BLOCK_TREE_H

#include <algorithm>
#include <array>
#include <cstddef>
#include <vector>

// Bounds on the existing BB1 centroids, not on HEALPix ancestors. The tree
// only skips entire ordered block ranges; callers still apply the BB1 test.
class DirectionBlockTree
{
    using Point = std::array<double, 3>;
    struct Bounds { Point lo, hi; };
    struct Node { std::size_t first, end, right; };  // right == 0 for a leaf
    static constexpr std::size_t leafBlocks = 16;
    std::vector<Node> nodes;
    std::vector<Bounds> bounds;  // one box per symmetry mate per node
    std::size_t mates = 0;

    std::size_t buildNode(const std::vector<double>& x, const std::vector<double>& y,
                         const std::vector<double>& z, std::size_t first, std::size_t end)
    {
        const auto id = nodes.size();
        nodes.push_back({first, end, 0});
        bounds.resize(nodes.size() * mates);
        if (end - first <= leafBlocks)
        {
            for (std::size_t m = 0; m < mates; ++m)
            {
                const auto k0 = first * mates + m;
                auto& b = bounds[id * mates + m];
                b.lo = b.hi = {x[k0], y[k0], z[k0]};
                for (auto k = k0 + mates; k < end * mates; k += mates)
                {
                    const Point p = {x[k], y[k], z[k]};
                    for (int axis = 0; axis < 3; ++axis)
                    {
                        b.lo[axis] = std::min(b.lo[axis], p[axis]);
                        b.hi[axis] = std::max(b.hi[axis], p[axis]);
                    }
                }
            }
        }
        else
        {
            const auto mid = first + (end - first) / 2;
            const auto left = buildNode(x, y, z, first, mid);
            const auto right = buildNode(x, y, z, mid, end);
            nodes[id].right = right;
            for (std::size_t m = 0; m < mates; ++m)
            {
                auto& b = bounds[id * mates + m];
                const auto& l = bounds[left * mates + m];
                const auto& r = bounds[right * mates + m];
                for (int axis = 0; axis < 3; ++axis)
                {
                    b.lo[axis] = std::min(l.lo[axis], r.lo[axis]);
                    b.hi[axis] = std::max(l.hi[axis], r.hi[axis]);
                }
            }
        }
        return id;
    }

    template <typename Visitor>
    void visitNode(std::size_t id, const Point& p, double cutoff, Visitor& f) const
    {
        const auto& n = nodes[id];
        const auto* b = bounds.data() + id * mates;
        // For each component select the actual stored extremum of the correct
        // sign. With the same dot-product order as BB1, its coordinatewise
        // upper bound is monotone also under rounding. The slack covers tiny
        // contraction/association differences for unit-vector operands.
        for (std::size_t m = 0; m < mates; ++m, ++b)
        {
            const double dot = p[0] * (p[0] < 0. ? b->lo[0] : b->hi[0])
                             + p[1] * (p[1] < 0. ? b->lo[1] : b->hi[1])
                             + p[2] * (p[2] < 0. ? b->lo[2] : b->hi[2]);
            if (dot < cutoff - 1e-12)
                continue;
            if (n.right)
            {
                visitNode(id + 1, p, cutoff, f);
                visitNode(n.right, p, cutoff, f);
            }
            else
                for (auto j = n.first; j < n.end; ++j)
                    f(j);
            return;
        }
    }

public:
    void build(const std::vector<double>& x, const std::vector<double>& y,
               const std::vector<double>& z, std::size_t stride)
    {
        nodes.clear(); bounds.clear(); mates = stride;
        if (mates && x.size() >= mates && x.size() % mates == 0 && x.size() == y.size() && x.size() == z.size())
            buildNode(x, y, z, 0, x.size() / mates);
    }
    bool empty() const { return nodes.empty(); }

    template <typename Visitor>
    void visit(double x, double y, double z, double cutoff, Visitor&& f) const
    {
        if (!empty()) visitNode(0, {x, y, z}, cutoff, f);
    }
};

#endif
