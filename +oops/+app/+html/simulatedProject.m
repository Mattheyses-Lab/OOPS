function project = simulatedProject()
%SIMULATEDPROJECT Exercise the production analysis with synthetic four-angle data.
    project = oops.model.Project("Simulated polarization");
    [x,y] = meshgrid(1:160,1:120);
    angles = reshape((0:3)*pi/4,1,1,1,1,4);

    for groupIndex = 1:2
        group = project.addGroup("Group " + groupIndex);
        for imageIndex = 1:2
            centerX = 43 + 8*imageIndex;
            centerY = 34 + 5*groupIndex;
            first = ((x-centerX)/25).^2 + ((y-centerY)/7).^2;
            second = ((x-111)/8).^2 + ((y-81)/20).^2;
            average = 180 + 2400*exp(-first) + 1800*exp(-second);
            phase = pi*(x/190 + y/310);
            modulation = 0.08 + 0.26*exp(-first) + 0.15*exp(-second);
            stack = uint16(average.*(1 + modulation.*cos(2*(angles-phase))));
            input = matlabx.image.Image5D.fromComponents(stack,Names="Simulated intensity");
            image = group.addImage(input,"Field " + imageIndex);
            mask = first <= 1 | second <= 1;
            image.setMask(mask,oops.analysis.segment.objectsFromMask(mask));
            oops.analysis.Analyzer.analyzeImages(image,project.Settings);
        end
    end
    project.Settings.ObjectMidlineScan.Source = "Order and Intensity";
    project.setActiveImage(project.Groups(1).Images(1));
    project.ActiveImage.setActiveObject(project.ActiveImage.Objects(1));
    project.markClean();
end
