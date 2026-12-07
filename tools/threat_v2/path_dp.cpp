// 与 model.path_dp 相同的状态转移；只减少全目录计算的 Python 循环开销。
#include <algorithm>
#include <cmath>
#include <limits>
#include <vector>
extern "C" void threat_path_dp(const double* cost, int n, int width, int start,
                              int max_shift, double movement, int* out) {
    const double barrier=1e6;
    std::vector<double> value(cost+(n-1)*width,cost+n*width), next(width);
    std::vector<int> choices(std::max(0,n-1)*width),occupied(width+1);
    for(int t=n-2;t>=0;--t) {
        occupied[0]=0;
        for(int j=0;j<width;++j) occupied[j+1]=occupied[j]+(cost[(t+1)*width+j]>=barrier);
        for(int j=0;j<width;++j) {
            double best=std::numeric_limits<double>::infinity();int choice=j;
            for(int delta=-max_shift;delta<=max_shift;++delta) {
                int k=j+delta;if(k<0||k>=width)continue;
                double v=value[k]+movement*std::abs(delta);
                if(occupied[std::max(j,k)+1]-occupied[std::min(j,k)]>0)v+=barrier;
                if(v<best){best=v;choice=k;}
            }
            choices[t*width+j]=choice;next[j]=cost[t*width+j]+best;
        }
        value.swap(next);
    }
    out[0]=start;
    for(int t=0;t<n-1;++t)out[t+1]=choices[t*width+out[t]];
}
