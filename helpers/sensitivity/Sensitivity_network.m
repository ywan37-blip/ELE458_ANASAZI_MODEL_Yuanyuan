function outDir = Sensitivity_network(trajectories, seeds)
%SENSITIVITY_NETWORK  Which settings of the trust network actually change the model?
%
%   Sensitivity_network               10 trajectories x 3 seeds  (100 settings, 300 runs)
%   Sensitivity_network(2, 1:2)       quick test (20 settings, 40 runs)
%
% Morris screening of every trust.* setting (see runMorris), with the network switched on.
% Everything else comes from props/model.props as it is now, so the reactive environment is
% included if it is switched on there. Besides the household and ecology outputs it measures the
% network's own: mean trust, loans per year, maize lent per year, share of debt repaid (trust.csv).
%
% Results and graphs: results/sensitivity_<date>_network/

if nargin < 1 || isempty(trajectories), trajectories = 10; end
if nargin < 2 || isempty(seeds), seeds = 1:3; end

% setting            meaning (TrustNetwork.h)                               default  range
% trust.kin          starting / baseline trust between kin                  0.8      0.3 - 1
% trust.neighbour    starting / baseline trust between non-kin neighbours   0.4      0 - 0.8
% trust.threshold    lenders refuse anyone trusted less than this          0.2      0 - 0.6
% trust.theta        share of its surplus a household offers to lend       0.5      0 - 1
% trust.mu           kg owed back per kg borrowed (1 = no interest)        1.0      1 - 1.5
% trust.eta          trust gained when a debt is repaid                    0.1      0 - 0.5
% trust.delta        trust lost when a debt is not repaid                  0.2      0 - 0.6
% trust.kappa        yearly drift of trust back to its baseline            0.05     0 - 0.3
% trust.radius       households within this many cells are neighbours      5        1 - 20
names = ["trust.kin", "trust.neighbour", "trust.threshold", "trust.theta", "trust.mu", ...
         "trust.eta", "trust.delta", "trust.kappa", "trust.radius"];
lb    = [0.3, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1];
ub    = [1.0, 0.8, 0.6, 1.0, 1.5, 0.5, 0.6, 0.3, 20];
isInt = names == "trust.radius";             % whole cells only

fixed = "viewer.output=false feature.trust.network=true";

addpath(fileparts(mfilename('fullpath')));
outDir = runMorris("network", names, lb, ub, isInt, fixed, trajectories, seeds);
end
