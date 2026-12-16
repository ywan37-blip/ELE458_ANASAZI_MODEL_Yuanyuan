function outDir = Sensitivity_soil(seeds)
%SENSITIVITY_SOIL  Does the soil fertility feature change the model? (off vs on, paired seeds)
%
%   Sensitivity_soil              seeds 1:20  (40 runs)
%   Sensitivity_soil(1:5)         quick test (10 runs)
%
% The soil feature has no settings of its own to vary: updateSoilFertility is still empty
% (marked TOcomplete in Model.cpp), and the only thing the switch does is make vegetation regrow
% in proportion to each tile's soil quality (Location::growVegetation, soilAffectsVeg). So the
% test is the switch itself: the same seeds with the feature off and on (see Compare_feature).
% The soil qualities come from spatial.variance, one of the original calibrated settings.
% The reactive environment must be on in model.props, or the switch can have no effect at all.
%
% Results and graphs: results/compare_<date>_soil/

if nargin < 1 || isempty(seeds), seeds = 1:20; end
addpath(fileparts(mfilename('fullpath')));
outDir = Compare_feature("feature.soil.fertility", seeds, "soil", "feature.reactive.environment=true env.level=2");
end
