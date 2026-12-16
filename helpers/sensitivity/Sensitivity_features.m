function outDir = Sensitivity_features(trajectories, seeds)
%SENSITIVITY_FEATURES  Which uncalibrated settings of the reactive environment, hunting and crop damage matter?
%
%   Sensitivity_features              10 trajectories x 3 seeds  (130 settings, 390 runs)
%   Sensitivity_features(2, 1:2)      quick test (26 settings, 52 runs)
%
% Everything not listed here comes from props/model.props as it is now. Results and graphs:
% results/sensitivity_<date>_features/ (see runMorris).

if nargin < 1 || isempty(trajectories), trajectories = 10; end
if nargin < 2 || isempty(seeds), seeds = 1:3; end

names = ["veg.start", "veg.growth", "veg.grazing", ...
         "prey.start", "prey.move", ...
         "pred.start", "pred.move", ...
         "hunt.radius", "hunt.rate", "hunt.meat.jackrabbit", ...
         "crop.damage.rate", "crop.damage.max"];
lb    = [0.3,  0.1, 0.0,   0.1, 0.0,   0.000, 0.0,   1,  0.0, 0.2,   0.0, 0.1];
ub    = [1.0,  1.5, 1.0,   3.0, 0.5,   0.020, 0.8,   15, 0.5, 1.5,   0.5, 0.9];
isInt = names == "hunt.radius";              % whole cells only

fixed = "viewer.output=false feature.reactive.environment=true env.level=2 env.record.spinup=0";

addpath(fileparts(mfilename('fullpath')));
outDir = runMorris("features", names, lb, ub, isInt, fixed, trajectories, seeds);
end
