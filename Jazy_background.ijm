//Version 0.0.2a
//-----------------------------------------------------------------------------------------
//---------------------------------------background-helper---------------------------------
//-----------------------------------------------------------------------------------------
function histoTOP(stripw){
		xwidth = getWidth();
		yheight = getHeight();
		i=yheight/stripw;
		makeRectangle(0,0,xwidth,i);
		getStatistics(area,mean,min,max);
		Dialog.create("mean gw");
		Dialog.addNumber("mean top", mean);
		Dialog.show();

		}


macro "get histogram top            [t]"{

stripw = 5;
Dialog.create("width of strip");
Dialog.addMessage("width of strip");
Dialog.addNumber("fraction: 1/",stripw);
Dialog.show();
stripw = Dialog.getNumber();

histoTOP(stripw);
run("Histogram");
}
//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------
function histoBOT(stripw){
		xwidth = getWidth();
		yheight = getHeight();
		i=yheight/stripw;
		makeRectangle(0,yheight-i,xwidth,i);
		getStatistics(area,mean,min,max);
		Dialog.create("mean gw");
		Dialog.addNumber("mean bottom", mean);
		Dialog.show();

		}


macro "get histogram bottom            [b]"{

stripw = 5;
Dialog.create("width of strip");
Dialog.addMessage("width of strip");
Dialog.addNumber("fraction: 1/",stripw);
Dialog.show();
stripw = Dialog.getNumber();

histoBOT(stripw);
run("Histogram");
}
//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------

function histoRIGHT(stripw){
		xwidth = getWidth();
		yheight = getHeight();
		i=xwidth/stripw;
		makeRectangle(xwidth-i-1,0,i,yheight);
		getStatistics(area,mean,min,max);
		Dialog.create("mean gw");
		Dialog.addNumber("mean right", mean);
		Dialog.show();
		}


macro "get histogram right            [r]"{

stripw = 5;
Dialog.create("width of strip");
Dialog.addMessage("width of strip");
Dialog.addNumber("fraction: 1/",stripw);
Dialog.show();
stripw = Dialog.getNumber();

histoRIGHT(stripw);
run("Histogram");
}


//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------

function histoLEFT(stripw){
		xwidth = getWidth();
		yheight = getHeight();
		i=xwidth/stripw;
		makeRectangle(0,0,i,yheight);
		getStatistics(area,mean,min,max);
		Dialog.create("mean gw");
		Dialog.addNumber("mean left", mean);
		Dialog.show();
		
		}


macro "get histogram left            [l]"{

stripw = 5;
Dialog.create("width of strip");
Dialog.addMessage("width of strip");
Dialog.addNumber("fraction: 1/",stripw);
Dialog.show();
stripw = Dialog.getNumber();

histoLEFT(stripw);
run("Histogram");

}



//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------
function histoBOT(stripw){
		xwidth = getWidth();
		yheight = getHeight();
		i=yheight/stripw;
		makeRectangle(0,yheight-i,xwidth,i);
		getStatistics(area,mean,min,max);
		Dialog.create("mean gw");
		Dialog.addNumber("mean bottom", mean);
		Dialog.show();

		}
function histoTOP(stripw){
		xwidth = getWidth();
		yheight = getHeight();
		i=yheight/stripw;
		makeRectangle(0,0,xwidth,i);
		getStatistics(area,mean,min,max);
		Dialog.create("mean gw");
		Dialog.addNumber("mean top", mean);
		Dialog.show();
		}


macro "correct top-bottom  sub  [f]"{

fname =getTitle();
xwidth = getWidth();
yheight = getHeight();
		
stripw = 5;
Dialog.create("width of strip");
Dialog.addMessage("width of strip");
Dialog.addNumber("fraction: 1/",stripw);
Dialog.show();
stripw = Dialog.getNumber();

histoTOP(stripw);
mean_TOP = Dialog.getNumber();

histoBOT(stripw);
mean_BOT = Dialog.getNumber();

diff  = mean_BOT - mean_TOP;

Dialog.create("difference BOT-TOP");
Dialog.addMessage("difference");
Dialog.addNumber("bottom - top =",diff);
Dialog.show();
diff = Dialog.getNumber();
diff =diff/(1-1/stripw);
print(diff);
x = abs(diff/256);
print(x);
run("Select None");
newImage("T-B-ramp", "8-bit ramp", yheight, xwidth , 1);
if (mean_BOT>mean_TOP){
	run("Rotate 90 Degrees Right");
	}
if (mean_BOT<mean_TOP){
	run("Rotate 90 Degrees Left");
}
run("Multiply...", "value="+x+"");
imageCalculator("Subtract create 32-bit", fname ,"T-B-ramp");
run("8-bit");
run("Histogram");
}



//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------



function histoLEFT(stripw){
		xwidth = getWidth();
		yheight = getHeight();
		i=xwidth/stripw;
		makeRectangle(0,0,i,yheight);
		getStatistics(area,mean,min,max);
		Dialog.create("mean gw");
		Dialog.addNumber("mean left", mean);
		Dialog.show();
		}
		
function histoRIGHT(stripw){
		xwidth = getWidth();
		yheight = getHeight();
		i=xwidth/stripw;
		makeRectangle(xwidth-i-1,0,i,yheight);
		getStatistics(area,mean,min,max);
		Dialog.create("mean gw");
		Dialog.addNumber("mean right", mean);
		Dialog.show();
		}


macro "correct left-right  sub  [d]"{

fname =getTitle();
xwidth = getWidth();
yheight = getHeight();
		
stripw = 5;
Dialog.create("width of strip");
Dialog.addMessage("width of strip");
Dialog.addNumber("fraction: 1/",stripw);
Dialog.show();
stripw = Dialog.getNumber();

histoLEFT(stripw);
mean_left = Dialog.getNumber();
histoRIGHT(stripw);
mean_right = Dialog.getNumber();

diff  = mean_left - mean_right;

Dialog.create("difference left-right");
Dialog.addMessage("difference");
Dialog.addNumber("left - right =",diff);
Dialog.show();
diff = Dialog.getNumber();
diff =diff*xwidth/(xwidth-(xwidth/stripw));

print(diff);
x = abs(diff/255);
print(x);
newImage("L-R-ramp", "8-bit ramp", xwidth, yheight, 1);
run("Multiply...", "value="+x+"");
if (diff>0){
	run("Flip Horizontally");
	}

imageCalculator("Subtract create", fname ,"L-R-ramp");
run("8-bit");
run("Histogram");
}

//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------
macro "correct center [z]" {

    fname = getTitle();
    xwidth = getWidth();
    yheight = getHeight();

    // Get tile number
    stripw = 6;

    Dialog.create("width selection");
    Dialog.addMessage("Number of tiles per dimension");
    Dialog.addNumber("Number of tiles:", stripw);
    Dialog.show();

    stripw = round(Dialog.getNumber());

    if (stripw < 1 || stripw > xwidth || stripw > yheight)
        exit("Invalid number of tiles");

    // Calculate tile dimensions
    twidth = xwidth/stripw;
    theight = yheight/stripw;

    // Measure all tiles
    a_mean = newArray(stripw*stripw);
    count = 0;

    for (i=1; i<=stripw; i++) {
        for (j=1; j<=stripw; j++) {

            makeRectangle(
                round(twidth*(i-1)),
                round(theight*(j-1)),
                round(twidth*i)-round(twidth*(i-1)),
                round(theight*j)-round(theight*(j-1))
            );

            getStatistics(area,mean,min,max);

            a_mean[count] = mean;
            count++;
        }
    }

    // Find maximum and minimum
    max_mean = a_mean[0];
    min_mean = a_mean[0];

    count = 0;

    for (i=1; i<=stripw; i++) {
        for (j=1; j<=stripw; j++) {

            temp = a_mean[count];

            if (temp > max_mean) {
                max_mean = temp;
                i_m = i;
                j_m = j;
            }

            if (temp < min_mean) {
                min_mean = temp;
            }

            count++;
        }
    }

    print("Maximum mean: ", max_mean);
    print("Minimum mean: ", min_mean);
    print("Maximum tile: ", i_m, j_m);

    // Determine centre of maximum tile
    x_st = round((i_m-0.5)*twidth);
    y_st = round((j_m-0.5)*theight);

    // Determine furthest image boundary
    if (x_st > xwidth/2)
        x_s = 0;
    else
        x_s = xwidth;

    if (y_st > yheight/2)
        y_s = 0;
    else
        y_s = yheight;

    // Calculate radial gradient canvas
    new_width = 2*abs(x_s-x_st);
    new_height = 2*abs(y_s-y_st);

    print("Centre: ", x_st, y_st);
    print("Canvas: ", new_width, new_height);

    // Determine difference
    diff = max_mean-min_mean;

    Dialog.create("Differences");
    Dialog.addMessage("Maximum mean - minimum mean");
    Dialog.addNumber("max - min =", diff);
    Dialog.show();

    diff = Dialog.getNumber();

    x = abs(diff/255);

    print("Correction factor: ", x);

    // Generate radial background
    newImage("C-radial", "RGB white",
        new_width, new_height, 1);

    run("Select All");
    run("Radial Gradient");
    run("8-bit");

    // Position original image within radial background
    if (x_s == 0)
        sel_x = 0;
    else
        sel_x = new_width-xwidth;

    if (y_s == 0)
        sel_y = 0;
    else
        sel_y = new_height-yheight;

    makeRectangle(sel_x,sel_y,xwidth,yheight);

    // Extract correction background
    run("Duplicate...", "title=backg");

    run("Multiply...", "value="+x);

    // Normalize background to zero minimum
    getStatistics(area,mean,min,max);

    run("Select All");
    run("Subtract...", "value="+min);

    // Subtract from original
    imageCalculator("Subtract create 32-bit",
        fname, "backg");

    run("8-bit");
    run("Histogram");
}




//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------
//-----------------------------------------------------------------------------------------
macro "rolling ball... [k]"{
run("Subtract Background...")
}

