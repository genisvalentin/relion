#include "src/direction_block_tree.h"
#include <algorithm>
#include <cmath>
#include <iostream>
#include <random>
#include <vector>

int main()
{
    std::mt19937 rng(199204);
    auto sample = [&] { return 2.*rng()/4294967296. - 1.; };
    unsigned tested = 0, pruned = 0;
    for (unsigned nm : {1u,2u,5u})
        for (unsigned nb : {0u,1u,15u,16u,17u,1025u,4099u})
        {
            std::vector<double> x(nm*nb), y(nm*nb), z(nm*nb);
            for (unsigned b=0;b<nb;++b)
                for (unsigned m=0;m<nm;++m)
                {
                    const auto k=b*nm+m;
                    // Spatially ordered runs, distinct sign per mate, uneven tails.
                    const double a=0.004*b+0.17*m;
                    x[k]=std::cos(a); y[k]=std::sin(a); z[k]=sample()*0.02;
                }
            DirectionBlockTree c;
            c.build(x,y,z,nm);
            for (int i=0;i<1024;++i)
            {
                const double a=sample(), b=sample(), d=sample();
                const auto dot=[&](size_t k) { return a*x[k]+b*y[k]+d*z[k]; };
                // Exactly on a leaf boundary, immediately on either side, or broad.
                double cutoff=nb ? dot(rng()%x.size()) : 0.;
                if (i%4==1) cutoff=std::nextafter(cutoff,1e30);
                if (i%4==2) cutoff=std::nextafter(cutoff,-1e30);
                if (i%4==3) cutoff=-2.;
                std::vector<size_t> want, got;
                for(size_t j=0;j<nb;++j)
                    for(size_t m=0;m<nm;++m)
                        if(dot(j*nm+m)>=cutoff) { want.push_back(j); break; }
                size_t visited=0;
                c.visit(a,b,d,cutoff,[&](size_t j){
                    ++visited;
                    for(size_t m=0;m<nm;++m)
                        if(dot(j*nm+m)>=cutoff) { got.push_back(j); break; }
                });
                if(want!=got) return 1;
                if(visited<nb) ++pruned;
                ++tested;
            }
        }
    if(!pruned) return 2;
    std::cout<<"H5_BLOCK_TREE_PASS tests="<<tested<<" pruned="<<pruned<<'\n';
}
