clear;
scriptDir=fileparts(mfilename('fullpath'));outDir=fullfile(scriptDir,'figures','correlations');if ~exist(outDir,'dir'),mkdir(outDir);end
projectDir = fileparts(fileparts(scriptDir));
T = readtable(fullfile(projectDir, 'helpers', 'comparisons', 'merged_annual_analysis.csv'));
vars={'simulation_households','move_pct','residence_move_pct','field_move_pct','mean_field_move_cells','pdsi','mean_recorded_yield','water_recorded_pct'};
X=T{:,vars};n=size(X,2);R=nan(n);
for a=1:n
 for b=1:n
  keep=isfinite(X(:,a))&isfinite(X(:,b));
  if nnz(keep)>3,rr=corrcoef(X(keep,a),X(keep,b));R(a,b)=rr(1,2);end
 end
end
figure('Color','w','Position',[100 100 1050 820]);imagesc(R,[-1 1]);axis square;colorbar;colormap(parula);set(gca,'XTick',1:n,'XTickLabel',strrep(vars,'_',' '),'XTickLabelRotation',45,'YTick',1:n,'YTickLabel',strrep(vars,'_',' '));title('Pearson correlations: annual levels (interpret cautiously)');
exportgraphics(gcf,fullfile(outDir,'01_correlation_matrix.png'),'Resolution',200);
writematrix(R,fullfile(scriptDir,'correlation_matrix.csv'));
prs=[2 6;2 7;1 6;1 7];
figure('Color','w','Position',[100 100 1000 800]);tiledlayout(2,2);
for k=1:size(prs,1)
 a=prs(k,1);b=prs(k,2);sel=isfinite(X(:,a))&isfinite(X(:,b));
 nexttile;scatter(X(sel,b),X(sel,a),12,T.year(sel),'filled');grid on;
 xlabel(strrep(vars{b},'_',' '));ylabel(strrep(vars{a},'_',' '));
 title(sprintf('r = %.2f (annual levels)',R(a,b)));colorbar;
end
exportgraphics(gcf,fullfile(outDir,'02_key_scatterplots.png'),'Resolution',200);
lagRange=0:15;rLag=nan(size(lagRange));rLagYield=rLag;
y=T.move_pct; pd=T.pdsi;yield=T.mean_recorded_yield;
for k=1:numel(lagRange)
 lag=lagRange(k); if lag==0, yy=y;pp=pd;zz=yield;else,yy=y(1+lag:end);pp=pd(1:end-lag);zz=yield(1:end-lag);end
 ok=isfinite(yy)&isfinite(pp);if nnz(ok)>3,cc=corrcoef(yy(ok),pp(ok));rLag(k)=cc(1,2);end
 ok=isfinite(yy)&isfinite(zz);if nnz(ok)>3,cc=corrcoef(yy(ok),zz(ok));rLagYield(k)=cc(1,2);end
end
figure('Color','w');plot(lagRange,rLag,'-o');hold on;plot(lagRange,rLagYield,'-s');yline(0,'k:');grid on;
legend('PDSI then movement','Yield then movement');xlabel('Environmental lead (years)');ylabel('Pearson r');title('Exploratory l correlations)');
exportgraphics(gcf,fullfile(outDir,'03_lagged_associations.png'),'Resolution',200);
