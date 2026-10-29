clear;
scriptDir = fileparts(mfilename('fullpath'));
projectDir = fileparts(fileparts(scriptDir));
outputsDir = fullfile(projectDir, 'outputs');
inputsDir = fullfile(projectDir, 'data');
outDir=fullfile(scriptDir,'figures','environment');if ~exist(outDir,'dir'),mkdir(outDir);end
E=readtable(fullfile(outputsDir,'environment.csv'));
C=readtable(fullfile(outputsDir,'cells.csv'));
CY=readtable(fullfile(outputsDir,'cell_years.csv'));
P=readtable(fullfile(inputsDir,'pdsi.csv'));
HY=readtable(fullfile(inputsDir,'hydro.csv'));
years=E.year;
figure('Color','w');tiledlayout(2,1);
nexttile;plot(years,E.pdsi_general,'LineWidth',.7);hold on;plot(years,movmean(E.pdsi_general,25),'LineWidth',1.6);yline(0,'k:');grid on;legend('Annual PDSI','25-year average');xlabel('Year (AD)');ylabel('PDSI');title('General valley drought index');
nexttile;plot(years,E.pdsi_upland,'LineWidth',1);hold on;plot(years,E.pdsi_natural,'LineWidth',1);plot(years,E.pdsi_kinbiko,'LineWidth',1);grid on;legend('Upland','Natural','Kinbiko');xlabel('Year (AD)');ylabel('PDSI');title('Zone-specific climatic conditions');
exportgraphics(gcf,fullfile(outDir,'01_drought.png'),'Resolution',200);
figure('Color','w');tiledlayout(2,1);
nexttile;plot(HY.year,HY.general);hold on;plot(HY.year,HY.north);plot(HY.year,HY.mid);plot(HY.year,HY.kinbiko);grid on;legend('General','North','Mid','Kinbiko');ylabel('Hydrological index');title('Water availability by zone');
nexttile;stairs(years,E.streams,'LineWidth',1.2);hold on;stairs(years,E.alluvium,'LineWidth',1.2);legend('Streams active','Alluvium active');ylim([-.1 1.2]);grid on;ylabel('Binary indicator');xlabel('Year (AD)');title('Time-varying water conditions');
exportgraphics(gcf,fullfile(outDir,'02_water_timeline.png'),'Resolution',200);
[~,pos]=ismember(CY.year,years);valid=pos>0;
meanYield=accumarray(pos(valid),CY.yield(valid),[numel(years) 1],@mean,NaN);
medianYield=accumarray(pos(valid),CY.yield(valid),[numel(years) 1],@median,NaN);
activeWater=accumarray(pos(valid),double(CY.water(valid)>0),[numel(years) 1],@mean,NaN)*100;
recorded=accumarray(pos(valid),1,[numel(years) 1],@sum,0);
figure('Color','w');tiledlayout(3,1);
nexttile;plot(years,meanYield);hold on;plot(years,medianYield);legend('Mean','Median');ylabel('Yield (recorded cells)');grid on;title('Recorded cell maize yields');
nexttile;plot(years,activeWater);ylabel('% recorded cells with water');grid on;
nexttile;plot(years,recorded);ylabel('Recorded cells');xlabel('Year (AD)');grid on;title('Observation coverage (important for interpretation)');
exportgraphics(gcf,fullfile(outDir,'03_yield_water_coverage.png'),'Resolution',200);
% Map zoning with ID values as given by cells.csv. Categorical mapping
% requires model's enum definitions to attach zone names.
zoneGrid=nan(120,80);zoneGrid(sub2ind(size(zoneGrid),C.y+1,C.x+1))=C.zone;
figure('Color','w');imagesc(0:79,0:119,zoneGrid);axis image xy;colorbar;title('Static land zone IDs');xlabel('X cell');ylabel('Y cell');
exportgraphics(gcf,fullfile(outDir,'04_zones.png'),'Resolution',200);
% Every 25 years: raw yield and water state from observed cell-year rows.
mapYears=800:25:1350;
for k=1:numel(mapYears)
 y=mapYears(k); sel=CY.year==y;
 Y=nan(120,80);W=nan(120,80); lin=sub2ind([120,80],CY.y(sel)+1,CY.x(sel)+1);
 Y(lin)=CY.yield(sel);W(lin)=CY.water(sel);
 fig=figure('Visible','off','Color','w','Position',[100 100 1150 430]);
 tiledlayout(1,2);
 nexttile;imagesc(0:79,0:119,Y,'AlphaData',~isnan(Y));axis image xy;colorbar;xlabel('X cell');ylabel('Y cell');title(sprintf('Maize yield, %d AD',y));
 nexttile;imagesc(0:79,0:119,W,'AlphaData',~isnan(W));axis image xy;colorbar;caxis([0 1]);xlabel('X cell');ylabel('Y cell');title('Water indicator (observed cells)');
 exportgraphics(fig,fullfile(outDir,sprintf('heatmap_%04d.png',y)),'Resolution',160);close(fig);
end
% Matrix of annual climate conditions across six historical zones.
clim=[P.general P.north P.mid P.natural P.upland P.kinbiko]';
figure('Color','w');imagesc(P.year,1:6,clim);colorbar;set(gca,'YTick',1:6,'YTickLabel',{'General','North','Mid','Natural','Upland','Kinbiko'});xlabel('Year (AD)');ylabel('Zone');title('Annual PDSI by zone');
exportgraphics(gcf,fullfile(outDir,'05_pdsi_heatmap.png'),'Resolution',200);
summary=table(years,meanYield,medianYield,activeWater,recorded,E.pdsi_general,E.streams,E.alluvium,...
'VariableNames',{'year','mean_recorded_yield','median_recorded_yield','pct_recorded_cells_water','n_recorded_cells','pdsi_general','streams','alluvium'});
writetable(summary,fullfile(scriptDir,'environment_annual_summary.csv'));
fprintf('Environment figures generated in %s; heatmaps at 25-year intervals.\n',outDir);
